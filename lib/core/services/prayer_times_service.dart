import 'dart:convert';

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
  PrayerTimesService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const String _cachePrefix = 'prayer_month_v1_';

  /// مواقيت اليوم + الأيام القادمة (أفق الجدولة والويدجت).
  Future<PrayerDaysData> fetchUpcomingDays(
    PrayerSettings settings, {
    int daysCount = scheduleHorizonDays + 1,
  }) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final end = today.add(Duration(days: daysCount - 1));

    final months = <({int year, int month})>{};
    var cursor = DateTime(today.year, today.month);
    while (!cursor.isAfter(DateTime(end.year, end.month))) {
      months.add((year: cursor.year, month: cursor.month));
      cursor = DateTime(cursor.year, cursor.month + 1);
    }

    final allDays = <DayPrayers>[];
    DateTime? fetchedAt;
    for (final month in months) {
      final result = await fetchMonth(settings, month.year, month.month);
      allDays.addAll(result.days);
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
      );
    }
    return PrayerDaysData(days: window, source: source, fetchedAt: fetchedAt);
  }

  /// مواقيت شهر كامل (لتقويم الشهر والتنقل بين الأيام).
  Future<PrayerDaysData> fetchMonth(
    PrayerSettings settings,
    int year,
    int month,
  ) async {
    try {
      final uri = Uri.https(
        'api.aladhan.com',
        '/v1/calendar/$year/$month',
        aladhanCalendarQuery(settings),
      );
      final response =
          await _client.get(uri).timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        return _cachedOrDemo(settings, year, month);
      }
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      final data = body['data'];
      if (data is! List || data.isEmpty) {
        return _cachedOrDemo(settings, year, month);
      }
      final days = <DayPrayers>[];
      for (final rawDay in data) {
        final day = _parseCalendarDay(
          Map<String, dynamic>.from(rawDay as Map),
          settings,
          PrayerTimesSource.network,
        );
        if (day != null) days.add(day);
      }
      if (days.isEmpty) return _cachedOrDemo(settings, year, month);
      days.sort((a, b) => a.date.compareTo(b.date));
      final fetchedAt = DateTime.now();
      await _saveCache(settings, year, month, days, fetchedAt);
      return PrayerDaysData(
        days: days,
        source: PrayerTimesSource.network,
        fetchedAt: fetchedAt,
      );
    } catch (_) {
      return _cachedOrDemo(settings, year, month);
    }
  }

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

  Future<PrayerDaysData> _cachedOrDemo(
    PrayerSettings settings,
    int year,
    int month,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey(settings, year, month));
      if (raw != null) {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        // تحقق مزدوج: البصمة داخل المحتوى أيضاً، لا المفتاح فقط.
        if (decoded['fingerprint'] == settings.timesFingerprint) {
          final days = <DayPrayers>[
            for (final rawDay in (decoded['days'] as List? ?? const []))
              DayPrayers.fromJson(
                Map<String, dynamic>.from(rawDay as Map),
                source: PrayerTimesSource.cache,
              ),
          ]..sort((a, b) => a.date.compareTo(b.date));
          if (days.isNotEmpty) {
            return PrayerDaysData(
              days: days,
              source: PrayerTimesSource.cache,
              fetchedAt: DateTime.tryParse('${decoded['fetchedAt']}'),
            );
          }
        }
      }
    } catch (_) {
      // تخزين تالف: نكمل للتجريبي الموسوم.
    }
    final now = DateTime.now();
    final demoDate = (year == now.year && month == now.month)
        ? DateTime(now.year, now.month, now.day)
        : DateTime(year, month, 1);
    return PrayerDaysData(
      days: [_demoDay(settings, demoDate)],
      source: PrayerTimesSource.demo,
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
