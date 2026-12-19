import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/prayer/prayer_logic.dart';
import '../../features/prayer/prayer_models.dart';
import '../../shared/models/prayer_time.dart';

/// خدمة مواقيت الصلاة (المرحلة السادسة): تقويم Aladhan بالإحداثيات
/// (GPS أو محافظة مختارة) مع طريقة الحساب والمذهب والفروق اليدوية،
/// وتخزين محلي لكل شهر بمفتاح يشمل بصمة الإعدادات حتى يعمل التطبيق
/// دون نت بعد أول تحديد، دون عرض مواقيت قديمة أو بإعدادات مختلفة
/// على أنها مواقيت اليوم.
///
/// لا نرسل timezonestring: Aladhan يستنتج المنطقة الزمنية من الإحداثيات،
/// والأوقات الراجعة بتوقيت موقع الصلاة نفسه (الجهاز مع صاحبه عادة).
class PrayerTimesService {
  PrayerTimesService({
    http.Client? client,
    this.fallbackConcurrency = 5,
    this.fallbackBatchInterval = const Duration(milliseconds: 550),
  }) : _client = client ?? http.Client();

  final http.Client _client;

  /// تزامن بديل الجلب اليومي: 5 طلبات معاً، ودفعة كل 550 مللي ثانية
  /// على الأقل، أي نحو 9 طلبات/ثانية كحد أقصى تحت حد Aladhan
  /// (12/ثانية) حتى لو ردّ السيرفر فوراً.
  final int fallbackConcurrency;
  final Duration fallbackBatchInterval;

  static const String _cachePrefix = 'prayer_month_v1_';

  /// E4: طلبات شهر جارية بمفتاح تخزينها. الرئيسية وتقويم الشهر
  /// يطلبان الشهر نفسه معاً، والتحديث الخلفي قد يصادفهما؛ طلب واحد
  /// يخدم الجميع بدل طلبين (أو 62 طلباً في بديل E5 اليومي).
  final Map<String, Future<PrayerDaysData>> _inFlightMonths = {};

  List<({int year, int month})> _monthsBetween(DateTime from, DateTime to) {
    final months = <({int year, int month})>[];
    var cursor = DateTime(from.year, from.month);
    while (!cursor.isAfter(DateTime(to.year, to.month))) {
      months.add((year: cursor.year, month: cursor.month));
      cursor = DateTime(cursor.year, cursor.month + 1);
    }
    return months;
  }

  /// E4 — المحفوظ وحده، فوراً وبلا شبكة، إن غطى نافذة اليوم والأفق
  /// **كاملة** بنفس بصمة الإعدادات، وإلا null فيسلك المستدعي طريق
  /// الشبكة القائم كما هو. التغطية الكاملة شرط سلامة لا تجميل:
  /// نافذة ناقصة تُعرض فوراً كانت ستزامن خطة مقصوصة قد تلغي أذاناً
  /// مجدولاً صالحاً بعدها، قبل أن يصل التحديث الخلفي. كاش لا يغطي
  /// اليوم (منتهٍ) أو ناقص أو تالف لا يُعرض كحالي ولا يُمسح ولا
  /// يُكتب فوقه هنا؛ القراءة لا تكتب شيئاً أصلاً.
  Future<PrayerDaysData?> cachedUpcomingDays(
    PrayerSettings settings, {
    int daysCount = scheduleHorizonDays + 1,
  }) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final end = DateTime(today.year, today.month, today.day + daysCount - 1);
    final byDate = <DateTime, DayPrayers>{};
    DateTime? fetchedAt;
    for (final month in _monthsBetween(today, end)) {
      final cached = await _readCache(settings, month.year, month.month);
      if (cached == null) continue;
      final cachedAt = cached.fetchedAt;
      if (cachedAt != null &&
          (fetchedAt == null || cachedAt.isBefore(fetchedAt))) {
        fetchedAt = cachedAt;
      }
      for (final day in cached.days) {
        final date = DateTime(day.date.year, day.date.month, day.date.day);
        if (date.isBefore(today) || date.isAfter(end)) continue;
        // يوم مكرر أو ناقص الصلوات: كاش لا يُوثق به للعرض الفوري،
        // فيُترك لطريق الشبكة (وفشلها يرجع به كما كان قبل E4).
        if (!_isSoundDay(day) || byDate.containsKey(date)) return null;
        byDate[date] = day;
      }
    }
    final window = <DayPrayers>[];
    for (var offset = 0; offset < daysCount; offset++) {
      // تاريخ لا مدة: 24 ساعة عبر تبديل توقيت صيفي ليست منتصف الليل.
      final day =
          byDate[DateTime(today.year, today.month, today.day + offset)];
      if (day == null) return null;
      window.add(day);
    }
    return PrayerDaysData(
      days: window,
      source: PrayerTimesSource.cache,
      fetchedAt: fetchedAt,
    );
  }

  /// E4 — شهر محفوظ فوراً إن كان مكتملاً وسليم الأيام، وإلا null.
  /// شهر ناقص لا يُعرض فورياً كأنه الشهر، ولا يُمسح: طريق الشبكة
  /// القائم يحدّثه، وفشلها يرجع به موسوماً كما كان قبل E4.
  Future<PrayerDaysData?> cachedMonth(
    PrayerSettings settings,
    int year,
    int month,
  ) async {
    final cached = await _readCache(settings, year, month);
    if (cached == null ||
        !isCompleteMonth(cached.days, year, month) ||
        !cached.days.every(_isSoundDay)) {
      return null;
    }
    return cached;
  }

  /// يوم يصلح للعرض الفوري: الصلوات الست كلها، بلا تكرار مفتاح.
  bool _isSoundDay(DayPrayers day) =>
      day.prayers.length == PrayerKey.values.length &&
      day.prayers.map((prayer) => prayer.key).toSet().length ==
          PrayerKey.values.length;

  /// مواقيت اليوم + الأيام القادمة (أفق الجدولة والويدجت).
  /// E4: هذا طريق التحديث من الشبكة كما كان (بديل E5 وفشله للمحفوظ
  /// أو التجريبي الموسوم)؛ العرض الفوري من [cachedUpcomingDays]
  /// وينسّقه المزوّد، فلا تتغير دلالة فشل أو تجريبي هنا.
  Future<PrayerDaysData> fetchUpcomingDays(
    PrayerSettings settings, {
    int daysCount = scheduleHorizonDays + 1,
  }) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final end = today.add(Duration(days: daysCount - 1));

    final months = _monthsBetween(today, end);

    final allDays = <DayPrayers>[];
    DateTime? fetchedAt;
    PrayerFetchFailure? currentMonthFailure;
    PrayerFetchFailure? anyFailure;
    for (final month in months) {
      final result = await fetchMonth(settings, month.year, month.month);
      allDays.addAll(result.days);
      anyFailure ??= result.failure;
      if (month.year == today.year && month.month == today.month) {
        currentMonthFailure = result.failure;
      }
      // أقدم وقت جلب بين الشهور الفعلية هو الأصدق لعمر البيانات كلها.
      final resultFetchedAt = result.fetchedAt;
      if (result.source != PrayerTimesSource.demo &&
          resultFetchedAt != null &&
          (fetchedAt == null || resultFetchedAt.isBefore(fetchedAt))) {
        fetchedAt = resultFetchedAt;
      }
    }

    // نافذة الأيام الفعلية فقط: يوم تجريبي من شهر بلا شبكة ولا تخزين
    // (عند عبور نهاية الشهر مثلاً) لا يدخل النافذة أبداً، حتى لا يُجدول
    // منه أذان ولا يلغي أذان أيام فعلية موجودة في الشهر الآخر. المصدر
    // يُشتق من الأيام الباقية نفسها لا من ترتيب جلب الشهور.
    final window = allDays
        .where(
          (day) =>
              day.source != PrayerTimesSource.demo &&
              !day.date.isBefore(today) &&
              !day.date.isAfter(end),
        )
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    final source = window.any((day) => day.source == PrayerTimesSource.cache)
        ? PrayerTimesSource.cache
        : PrayerTimesSource.network;

    // إن لم يحتوِ النطاق على اليوم فعلاً (تخزين قديم أو فشل كامل)
    // لا نخترع مواقيت: نرجع التجريبي الموسوم صراحة.
    final hasToday = window.any(
      (day) =>
          day.date.year == today.year &&
          day.date.month == today.month &&
          day.date.day == today.day,
    );
    if (!hasToday) {
      return PrayerDaysData(
        days: [_demoDay(settings, today)],
        source: PrayerTimesSource.demo,
        failure: currentMonthFailure ?? anyFailure,
      );
    }
    return PrayerDaysData(
      days: window,
      source: source,
      fetchedAt: fetchedAt,
      // سبب الفشل يُعرض فقط إن كنا على المحفوظ فعلاً؛ بيانات شبكية
      // لليوم لا تُوسم بفشل شهر لاحق في الواجهة الرئيسية.
      failure: source == PrayerTimesSource.cache ? anyFailure : null,
    );
  }

  /// مواقيت شهر كامل (لتقويم الشهر والتنقل بين الأيام).
  ///
  /// E5: طلب الشهر أولاً؛ إن ردّ السيرفر بخطأ من جهته (5xx — حالة
  /// Aladhan في 17 ديسمبر 2026 لأي مدينة غير مخزنة عنده) أو ببيانات
  /// غير صالحة، نجلب الشهر يوماً بيوم من نقطة اليوم الواحد العاملة،
  /// بنفس التحليل والكاش، ولا نقبل إلا شهراً مكتملاً. عند انقطاع النت
  /// أو 429 لا بديل. أي فشل أخير يرجع بالمحفوظ أو التجريبي الموسوم
  /// مع سبب الفشل صراحة، ولا يمس الإشعارات أبداً (قرار المزامنة).
  Future<PrayerDaysData> fetchMonth(
    PrayerSettings settings,
    int year,
    int month,
  ) {
    // E4: نفس الشهر بنفس البصمة جارٍ فعلاً = نفس الوعد، لا طلب ثانٍ.
    // يُرفع من الخريطة عند انتهائه أياً كانت نتيجته، فطلب لاحق
    // (تحديث يدوي مثلاً) يجلب من جديد كما كان.
    final key = _cacheKey(settings, year, month);
    return _inFlightMonths.putIfAbsent(
      key,
      // جسم كتلة لا سهم: remove يرجع الوعد نفسه، وwhenComplete
      // ينتظر ما يرجع له — سهم هنا تعليق ذاتي لا ينتهي (أمسكه الاختبار).
      () => _fetchMonth(settings, year, month).whenComplete(() {
        _inFlightMonths.remove(key);
      }),
    );
  }

  Future<PrayerDaysData> _fetchMonth(
    PrayerSettings settings,
    int year,
    int month,
  ) async {
    final calendar = await _fetchCalendarMonth(settings, year, month);
    var days = calendar.days;
    var failure = calendar.failure;
    if (days == null && calendar.canFallback) {
      final fallback = await _fetchTimingsMonth(settings, year, month);
      days = fallback.days;
      failure = fallback.failure ?? failure;
    }
    if (days == null) return _cachedOrDemo(settings, year, month, failure);
    days.sort((a, b) => a.date.compareTo(b.date));
    final fetchedAt = DateTime.now();
    await _saveCache(settings, year, month, days, fetchedAt);
    return PrayerDaysData(
      days: days,
      source: PrayerTimesSource.network,
      fetchedAt: fetchedAt,
    );
  }

  Future<
          ({
            List<DayPrayers>? days,
            PrayerFetchFailure? failure,
            bool canFallback
          })>
      _fetchCalendarMonth(PrayerSettings settings, int year, int month) async {
    try {
      final uri = Uri.https(
        'api.aladhan.com',
        '/v1/calendar/$year/$month',
        aladhanCalendarQuery(settings),
      );
      final response =
          await _client.get(uri).timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        return (
          days: null,
          failure: PrayerFetchFailure.serverError,
          canFallback: prayerFallbackAllowed(
            statusCode: response.statusCode,
            invalidResponse: false,
          ),
        );
      }
      final body = jsonDecode(response.body);
      final data = body is Map ? body['data'] : null;
      if (data is! List || data.isEmpty) {
        return (
          days: null,
          failure: PrayerFetchFailure.serverError,
          canFallback: true,
        );
      }
      final days = <DayPrayers>[];
      for (final rawDay in data) {
        if (rawDay is! Map) continue;
        final day = _parseCalendarDay(
          Map<String, dynamic>.from(rawDay),
          settings,
          PrayerTimesSource.network,
        );
        if (day != null) days.add(day);
      }
      if (days.isEmpty) {
        return (
          days: null,
          failure: PrayerFetchFailure.serverError,
          canFallback: true,
        );
      }
      return (days: days, failure: null, canFallback: false);
    } on FormatException {
      // ردّ وصل لكنه ليس JSON صالحاً: خطأ سيرفر، والبديل يستحق المحاولة.
      return (
        days: null,
        failure: PrayerFetchFailure.serverError,
        canFallback: true,
      );
    } catch (error) {
      return (days: null, failure: _failureOf(error), canFallback: false);
    }
  }

  /// بديل الجلب: الشهر يوماً بيوم من ‎/v1/timings/{DD-MM-YYYY}‎ بنفس
  /// معاملات طلب الشهر ونفس تحليل اليوم. دفعات متزامنة محدودة وموزونة
  /// زمنياً تحت حد المعدل، وشهر ناقص يُرفض كله (انظر isCompleteMonth).
  Future<({List<DayPrayers>? days, PrayerFetchFailure? failure})>
      _fetchTimingsMonth(PrayerSettings settings, int year, int month) async {
    final dates = datesOfMonth(year, month);
    final days = <DayPrayers>[];
    PrayerFetchFailure? failure;
    for (var start = 0; start < dates.length; start += fallbackConcurrency) {
      final batchStarted = DateTime.now();
      final batch = dates.skip(start).take(fallbackConcurrency);
      final results = await Future.wait([
        for (final date in batch) _fetchTimingsDay(settings, date),
      ]);
      for (final result in results) {
        if (result.day != null) days.add(result.day!);
        failure ??= result.failure;
      }
      // فشل يوم واحد يعني شهراً ناقصاً مرفوضاً أصلاً: لا نهدر بقية
      // الطلبات على سيرفر متعثر.
      if (failure != null) return (days: null, failure: failure);
      final isLast = start + fallbackConcurrency >= dates.length;
      if (!isLast) {
        final elapsed = DateTime.now().difference(batchStarted);
        if (elapsed < fallbackBatchInterval) {
          await Future<void>.delayed(fallbackBatchInterval - elapsed);
        }
      }
    }
    if (!isCompleteMonth(days, year, month)) {
      return (days: null, failure: PrayerFetchFailure.serverError);
    }
    return (days: days, failure: null);
  }

  Future<({DayPrayers? day, PrayerFetchFailure? failure})> _fetchTimingsDay(
    PrayerSettings settings,
    DateTime date,
  ) async {
    try {
      final uri = Uri.https(
        'api.aladhan.com',
        '/v1/timings/${aladhanTimingsDate(date)}',
        aladhanCalendarQuery(settings),
      );
      final response =
          await _client.get(uri).timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        return (day: null, failure: PrayerFetchFailure.serverError);
      }
      final body = jsonDecode(response.body);
      final data = body is Map ? body['data'] : null;
      if (data is! Map) {
        return (day: null, failure: PrayerFetchFailure.serverError);
      }
      final day = _parseCalendarDay(
        Map<String, dynamic>.from(data),
        settings,
        PrayerTimesSource.network,
      );
      // يوم بتاريخ غير المطلوب بيانات سيرفر خاطئة، لا يُقبل بتاريخه.
      if (day == null ||
          day.date.year != date.year ||
          day.date.month != date.month ||
          day.date.day != date.day) {
        return (day: null, failure: PrayerFetchFailure.serverError);
      }
      return (day: day, failure: null);
    } on FormatException {
      return (day: null, failure: PrayerFetchFailure.serverError);
    } catch (error) {
      return (day: null, failure: _failureOf(error));
    }
  }

  /// انقطاع/مهلة/خطأ شبكة = لا اتصال؛ غير ذلك خطأ غير متوقع لا ننسبه
  /// لنت المستخدم.
  PrayerFetchFailure _failureOf(Object error) => error is SocketException ||
          error is TimeoutException ||
          error is http.ClientException
      ? PrayerFetchFailure.noConnection
      : PrayerFetchFailure.serverError;

  DayPrayers? _parseCalendarDay(
    Map<String, dynamic> raw,
    PrayerSettings settings,
    PrayerTimesSource source,
  ) {
    final timings = raw['timings'];
    final dateMap = raw['date'];
    if (timings is! Map || dateMap is! Map) return null;
    final gregorian = dateMap['gregorian'];
    if (gregorian is! Map) return null;
    // صيغة Aladhan: "16-12-2026"
    final dateText = gregorian['date'] as String?;
    if (dateText == null) return null;
    final parts = dateText.split('-');
    if (parts.length != 3) return null;
    final day = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    final year = int.tryParse(parts[2]);
    if (day == null || month == null || year == null) return null;
    final date = DateTime(year, month, day);

    final prayers = <PrayerTime>[];
    for (final key in PrayerKey.values) {
      final time = parseAladhanTiming(timings[key.aladhanKey] as String?, date);
      if (time == null) return null;
      prayers.add(PrayerTime(key: key, time: time));
    }

    String? hijriLabel;
    int? hijriDay;
    final hijri = dateMap['hijri'];
    if (hijri is Map) {
      final hijriMonth = hijri['month'];
      final monthName = hijriMonth is Map ? hijriMonth['ar'] : null;
      if (hijri['day'] != null && monthName != null && hijri['year'] != null) {
        hijriLabel = '${hijri['day']} $monthName ${hijri['year']} هـ';
      }
      hijriDay = int.tryParse('${hijri['day']}');
    }

    return DayPrayers(
      date: date,
      prayers: prayers,
      cityLabel: settings.effectiveLocation.label,
      source: source,
      hijriLabel: hijriLabel,
      hijriDay: hijriDay,
    );
  }

  String _cacheKey(PrayerSettings settings, int year, int month) =>
      '$_cachePrefix${settings.timesFingerprint}_$year-$month';

  Future<void> _saveCache(
    PrayerSettings settings,
    int year,
    int month,
    List<DayPrayers> days,
    DateTime fetchedAt,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _cacheKey(settings, year, month),
        jsonEncode({
          'fingerprint': settings.timesFingerprint,
          'fetchedAt': fetchedAt.toIso8601String(),
          'days': [for (final day in days) day.toJson()],
        }),
      );
    } catch (_) {
      // فشل التخزين لا يكسر عرض المواقيت الحالية.
    }
  }

  /// قراءة كاش شهر كما خُزّن، بلا كتابة وبلا حذف أياً كان حاله:
  /// غائب أو بصمة مخالفة أو تالف البنية = null والمحفوظ على القرص
  /// كما هو بتاتاً. صرامة «يصلح للعرض الفوري» في مستدعيي E4 وحدهما؛
  /// رجوع فشل الشبكة يبقى متسامحاً كما كان قبل E4.
  Future<PrayerDaysData?> _readCache(
    PrayerSettings settings,
    int year,
    int month,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey(settings, year, month));
      if (raw == null) return null;
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      // تحقق مزدوج: البصمة داخل المحتوى أيضاً، لا المفتاح فقط.
      if (decoded['fingerprint'] != settings.timesFingerprint) return null;
      final days = <DayPrayers>[
        for (final rawDay in (decoded['days'] as List? ?? const []))
          DayPrayers.fromJson(
            Map<String, dynamic>.from(rawDay as Map),
            source: PrayerTimesSource.cache,
          ),
      ]..sort((a, b) => a.date.compareTo(b.date));
      if (days.isEmpty) return null;
      return PrayerDaysData(
        days: days,
        source: PrayerTimesSource.cache,
        fetchedAt: DateTime.tryParse('${decoded['fetchedAt']}'),
      );
    } catch (_) {
      return null;
    }
  }

  Future<PrayerDaysData> _cachedOrDemo(
    PrayerSettings settings,
    int year,
    int month,
    PrayerFetchFailure? failure,
  ) async {
    final cached = await _readCache(settings, year, month);
    if (cached != null) {
      return PrayerDaysData(
        days: cached.days,
        source: PrayerTimesSource.cache,
        fetchedAt: cached.fetchedAt,
        failure: failure,
      );
    }
    final now = DateTime.now();
    final demoDate = (year == now.year && month == now.month)
        ? DateTime(now.year, now.month, now.day)
        : DateTime(year, month, 1);
    return PrayerDaysData(
      days: [_demoDay(settings, demoDate)],
      source: PrayerTimesSource.demo,
      failure: failure,
    );
  }

  /// بيانات تجريبية عند غياب الشبكة والتخزين — موسومة صراحة في الواجهة،
  /// ولا تُجدول منها إشعارات أذان أبداً.
  DayPrayers _demoDay(PrayerSettings settings, DateTime date) {
    DateTime at(int hour, int minute) =>
        DateTime(date.year, date.month, date.day, hour, minute);
    return DayPrayers(
      date: date,
      cityLabel: settings.effectiveLocation.label,
      source: PrayerTimesSource.demo,
      prayers: [
        PrayerTime(key: PrayerKey.fajr, time: at(5, 9)),
        PrayerTime(key: PrayerKey.sunrise, time: at(6, 36)),
        PrayerTime(key: PrayerKey.dhuhr, time: at(11, 49)),
        PrayerTime(key: PrayerKey.asr, time: at(14, 38)),
        PrayerTime(key: PrayerKey.maghrib, time: at(16, 56)),
        PrayerTime(key: PrayerKey.isha, time: at(18, 19)),
      ],
    );
  }
}
