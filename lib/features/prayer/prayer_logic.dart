import 'dart:convert';

import '../../shared/models/prayer_time.dart';
import 'prayer_models.dart';

/// منطق نقي للمرحلة السادسة: تحويل مواقيت Aladhan، معاملات الطلب
/// (طريقة/مذهب/tune)، الصلاة القادمة عبر منتصف الليل، خطة الإشعارات،
/// وبيانات الويدجت. لا Flutter هنا حتى يُختبر بمرآة Python واختبارات Dart.

/// تحويل وقت Aladhan («05:09» وقد يحمل لاحقة منطقة زمنية) إلى DateTime
/// في تاريخ اليوم المطلوب. يرجع null عند صيغة غير صالحة بدل التخمين.
DateTime? parseAladhanTiming(String? raw, DateTime date) {
  if (raw == null) return null;
  final cleaned = raw.split(' ').first.trim();
  final parts = cleaned.split(':');
  if (parts.length != 2) return null;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null || minute == null) return null;
  if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
  return DateTime(date.year, date.month, date.day, hour, minute);
}

/// قيمة معامل tune في Aladhan: تسع قيم بالدقائق بترتيب
/// Imsak, Fajr, Sunrise, Dhuhr, Asr, Maghrib, Sunset, Isha, Midnight.
/// نضبط الستة المعروضة ونترك الإمساك والغروب ومنتصف الليل صفراً.
String tuneParameter(PrayerSettings settings) {
  int tune(PrayerKey key) => settings.tuneFor(key);
  return [
    0,
    tune(PrayerKey.fajr),
    tune(PrayerKey.sunrise),
    tune(PrayerKey.dhuhr),
    tune(PrayerKey.asr),
    tune(PrayerKey.maghrib),
    0,
    tune(PrayerKey.isha),
    0,
  ].join(',');
}

/// معاملات طلب تقويم Aladhan بالإحداثيات (طريقة الحساب والمذهب والفروق).
Map<String, String> aladhanCalendarQuery(PrayerSettings settings) {
  final location = settings.effectiveLocation;
  return {
    'latitude': location.latitude.toStringAsFixed(6),
    'longitude': location.longitude.toStringAsFixed(6),
    'method': '${settings.methodId}',
    'school': '${settings.school}',
    'tune': tuneParameter(settings),
  };
}

/// الصلاة المفروضة القادمة من قائمة أيام (تتجاوز الشروق، وتعبر منتصف
/// الليل إلى فجر اليوم التالي الموجود في القائمة). null إن انتهت القائمة.
({PrayerTime prayer, bool isTomorrow})? nextObligatoryPrayer(
  List<DayPrayers> days,
  DateTime now,
) {
  for (final day in days) {
    for (final prayer in day.prayers) {
      if (!prayer.key.isObligatory) continue;
      if (prayer.time.isAfter(now)) {
        final isTomorrow =
            prayer.time.day != now.day ||
            prayer.time.month != now.month ||
            prayer.time.year != now.year;
        return (prayer: prayer, isTomorrow: isTomorrow);
      }
    }
  }
  return null;
}

/// تنسيق ساعة عربي 12 ساعة: «5:09 ص».
String formatClock(DateTime time) {
  final hour12 = time.hour % 12 == 0 ? 12 : time.hour % 12;
  final minute = time.minute.toString().padLeft(2, '0');
  final suffix = time.hour < 12 ? 'ص' : 'م';
  return '$hour12:$minute $suffix';
}

/// عدّاد «HH:MM:SS» للواجهة.
String formatCountdown(Duration duration) {
  final safe = duration.isNegative ? Duration.zero : duration;
  final h = safe.inHours.toString().padLeft(2, '0');
  final m = (safe.inMinutes % 60).toString().padLeft(2, '0');
  final s = (safe.inSeconds % 60).toString().padLeft(2, '0');
  return '$h:$m:$s';
}

/// وقت متبقٍّ مختصر للويدجت والإشعارات: «متبقي 2:15» أو «متبقي 45 دقيقة».
String formatRemainingShort(Duration duration) {
  final safe = duration.isNegative ? Duration.zero : duration;
  if (safe.inHours >= 1) {
    final m = (safe.inMinutes % 60).toString().padLeft(2, '0');
    return 'متبقي ${safe.inHours}:$m';
  }
  if (safe.inMinutes >= 1) return 'متبقي ${safe.inMinutes} دقيقة';
  return 'الآن';
}

/// نوع إشعار مخطط.
enum PlannedNotificationKind {
  /// أذان/تنبيه وقت الصلاة نفسه.
  prayerTime,

  /// تنبيه قبل الصلاة.
  preAlert,

  /// إشعار إقامة بعد الصلاة.
  iqama,

  /// تذكير أذكار الصباح/المساء (من إعدادات المرحلة الرابعة).
  azkarMorning,
  azkarEvening,
}

/// إشعار واحد في خطة الجدولة (حساب أوقات نقي قبل تسليمه للحزمة).
class PlannedNotification {
  const PlannedNotification({
    required this.id,
    required this.kind,
    required this.when,
    required this.title,
    required this.body,
    this.prayerKey,
    this.sound = AdhanSound.shortAlert,
  });

  final int id;
  final PlannedNotificationKind kind;
  final DateTime when;
  final String title;
  final String body;
  final PrayerKey? prayerKey;
  final AdhanSound sound;
}

/// إعدادات تذكير الأذكار كما حُفظت في المرحلة الرابعة (نسخة منطقية
/// مستقلة حتى لا يعتمد منطق الصلاة على واجهة الأذكار).
class AzkarReminderPlan {
  const AzkarReminderPlan({
    this.morningEnabled = false,
    this.morningHour = 6,
    this.morningMinute = 0,
    this.eveningEnabled = false,
    this.eveningHour = 17,
    this.eveningMinute = 0,
  });

  final bool morningEnabled;
  final int morningHour;
  final int morningMinute;
  final bool eveningEnabled;
  final int eveningHour;
  final int eveningMinute;
}

/// أقصى أفق جدولة: 14 يوماً من الآن (15 يوماً تقويمياً بحد أقصى).
/// عند أقصى إعدادات (6 أوقات × تنبيه+وقت+إقامة + تذكيرا أذكار)
/// المجموع نحو 285 إشعاراً، دون حد سامسونج المُبلّغ
/// عنه (500 منبه) ودون إغراق النظام. بعد الأفق يلزم فتح التطبيق للتمديد،
/// ويُقال ذلك للمستخدم صراحة.
const int scheduleHorizonDays = 14;

/// أول معرف في نطاق المعرفات الحتمية (E2). النطاق القديم قبل E2 كان
/// تسلسلياً من 100 (حتى ~384)، ومعرف الاختبار الفوري 9999؛ لا تداخل.
const int deterministicIdBase = 1000000;

/// خانات محجوزة لكل يوم تقويمي: 6 صلوات × 3 أنواع (مبكر/وقت/إقامة)
/// + تذكيرا أذكار = 20 مستخدمة من 32، والباقي احتياطي مستقبلي.
const int notificationSlotsPerDay = 32;

/// معرف حتمي ثابت لإشعار واحد: يعتمد فقط على تاريخ الصلاة المرجعي
/// (يوم الصلاة لا لحظة التنبيه، فالمبكر قبل منتصف الليل لا يغيّر
/// معرفه) ونوعه وصلاته — لا على الجيل ولا ترتيب الخطة ولا المدينة
/// ولا طريقة الحساب. لذلك إعادة جدولة نفس الإشعار بوقت جديد تستبدله
/// في النظام بدل تكراره، وتغيير الإعدادات لا يبدّل معرفات الباقين.
///
/// التخطيط: [deterministicIdBase] + رقم اليوم منذ 2020-01-01 × 32
/// + خانة (صلاة: index×3 + 0 مبكر/1 وقت/2 إقامة، أذكار صباح 18،
/// مساء 19). ضمن int أندرويد لعقود، وبلا تصادم بالبناء.
int deterministicNotificationId({
  required DateTime anchorDate,
  required PlannedNotificationKind kind,
  PrayerKey? prayerKey,
}) {
  final dayNumber = DateTime.utc(
    anchorDate.year,
    anchorDate.month,
    anchorDate.day,
  ).difference(DateTime.utc(2020)).inDays;
  final int slot;
  switch (kind) {
    case PlannedNotificationKind.preAlert:
      slot = prayerKey!.index * 3;
    case PlannedNotificationKind.prayerTime:
      slot = prayerKey!.index * 3 + 1;
    case PlannedNotificationKind.iqama:
      slot = prayerKey!.index * 3 + 2;
    case PlannedNotificationKind.azkarMorning:
      slot = 18;
    case PlannedNotificationKind.azkarEvening:
      slot = 19;
  }
  return deterministicIdBase + dayNumber * notificationSlotsPerDay + slot;
}

/// هل المعرف من نطاق E2 الحتمي؟ (لتمييز إشعاراتنا عند إلغاء الزائد)
bool isDeterministicNotificationId(int id) => id >= deterministicIdBase;

/// نطاق معرفات ما قبل E2 التسلسلية (100 + حتى 285 إشعاراً، بهامش أمان).
bool isLegacyNotificationId(int id) => id >= 100 && id < 500;

/// بناء خطة إشعارات كاملة من المواقيت والإعدادات.
/// - لا تُجدول أوقات ماضية (تُستبعد عند التخطيط لا عند التسليم).
/// - الشروق بلا أذان كامل حتى لو اختاره المستخدم خطأً في بيانات قديمة:
///   يُخفَّض إلى تنبيه قصير لأن الشروق ليس صلاة.
/// - المعرفات حتمية ثابتة (E2، انظر [deterministicNotificationId])،
///   فإعادة المزامنة تستبدل لا تكرر، ومحرك المزامنة يجدول الجديد ثم
///   يتحقق ثم يلغي الزائد فقط.
List<PlannedNotification> buildNotificationPlan({
  required List<DayPrayers> days,
  required PrayerSettings settings,
  required AzkarReminderPlan azkar,
  required DateTime now,
}) {
  final plan = <PlannedNotification>[];

  void add({
    required PlannedNotificationKind kind,
    required DateTime when,
    required DateTime anchorDate,
    required String title,
    required String body,
    PrayerKey? prayerKey,
    AdhanSound sound = AdhanSound.shortAlert,
  }) {
    if (!when.isAfter(now)) return;
    plan.add(
      PlannedNotification(
        id: deterministicNotificationId(
          anchorDate: anchorDate,
          kind: kind,
          prayerKey: prayerKey,
        ),
        kind: kind,
        when: when,
        title: title,
        body: body,
        prayerKey: prayerKey,
        sound: sound,
      ),
    );
  }

  final horizonEnd = now.add(const Duration(days: scheduleHorizonDays));

  if (settings.notificationsEnabled) {
    for (final day in days) {
      if (day.date.isAfter(horizonEnd)) continue;
      for (final prayer in day.prayers) {
        final setting = settings.notificationFor(prayer.key);
        if (!setting.enabled) continue;
        final sound =
            prayer.key == PrayerKey.sunrise &&
                setting.sound == AdhanSound.fullAdhan
            ? AdhanSound.shortAlert
            : setting.sound;

        if (setting.preAlertMinutes > 0) {
          add(
            kind: PlannedNotificationKind.preAlert,
            anchorDate: day.date,
            when: prayer.time.subtract(
              Duration(minutes: setting.preAlertMinutes),
            ),
            title: 'اقترب وقت ${prayer.name}',
            body:
                '${prayer.name} بعد ${setting.preAlertMinutes} دقيقة (${formatClock(prayer.time)}) – ${day.cityLabel}',
            prayerKey: prayer.key,
            sound: AdhanSound.shortAlert,
          );
        }

        add(
          kind: PlannedNotificationKind.prayerTime,
          anchorDate: day.date,
          when: prayer.time,
          title: prayer.key == PrayerKey.sunrise
              ? 'وقت الشروق'
              : 'حان وقت صلاة ${prayer.name}',
          body: prayer.key == PrayerKey.sunrise
              ? 'الشروق ${formatClock(prayer.time)} – ${day.cityLabel}'
              : '${prayer.name} ${formatClock(prayer.time)} – ${day.cityLabel}',
          prayerKey: prayer.key,
          sound: sound,
        );

        if (setting.iqamaEnabled && prayer.key.isObligatory) {
          add(
            kind: PlannedNotificationKind.iqama,
            anchorDate: day.date,
            when: prayer.time.add(Duration(minutes: setting.iqamaMinutes)),
            title: 'إقامة صلاة ${prayer.name}',
            body: 'مرّت ${setting.iqamaMinutes} دقيقة على أذان ${prayer.name}',
            prayerKey: prayer.key,
            sound: AdhanSound.shortAlert,
          );
        }
      }
    }
  }

  // تذكيرات الأذكار يومية على مدى الأفق نفسه بالأوقات المحفوظة.
  for (var offset = 0; offset <= scheduleHorizonDays; offset++) {
    final date = DateTime(now.year, now.month, now.day + offset);
    if (azkar.morningEnabled) {
      add(
        kind: PlannedNotificationKind.azkarMorning,
        anchorDate: date,
        when: DateTime(
          date.year,
          date.month,
          date.day,
          azkar.morningHour,
          azkar.morningMinute,
        ),
        title: 'أذكار الصباح',
        body: 'ابدأ يومك بأذكار الصباح من رفيق',
      );
    }
    if (azkar.eveningEnabled) {
      add(
        kind: PlannedNotificationKind.azkarEvening,
        anchorDate: date,
        when: DateTime(
          date.year,
          date.month,
          date.day,
          azkar.eveningHour,
          azkar.eveningMinute,
        ),
        title: 'أذكار المساء',
        body: 'اختم يومك بأذكار المساء من رفيق',
      );
    }
  }

  plan.sort((a, b) => a.when.compareTo(b.when));
  // المعرفات حتمية أصلاً: لا إعادة ترقيم بعد الفرز (E2).
  return plan;
}

/// بيانات الويدجت كنصوص جاهزة للحفظ عبر home_widget.
/// `upcoming_entries` قائمة «الاسم|epochMillis|الساعة» مفصولة بـ«;»
/// حتى يستطيع كود أندرويد الأصلي التقدّم للصلاة التالية وحساب المتبقي
/// وحده عند كل تحديث، دون فتح التطبيق.
Map<String, String> buildWidgetData({
  required List<DayPrayers> days,
  required DateTime now,
}) {
  final today = days.isEmpty ? null : days.first;
  final upcoming = <PrayerTime>[];
  for (final day in days) {
    for (final prayer in day.prayers) {
      if (prayer.key.isObligatory && prayer.time.isAfter(now)) {
        upcoming.add(prayer);
      }
    }
  }
  final next = upcoming.isEmpty ? null : upcoming.first;
  final entries = upcoming
      .take(10)
      .map(
        (prayer) =>
            '${prayer.name}|${prayer.time.millisecondsSinceEpoch}|${formatClock(prayer.time)}',
      )
      .join(';');
  final todayLines = today == null
      ? ''
      : today.prayers
            .map((prayer) => '${prayer.name}  ${formatClock(prayer.time)}')
            .join('\n');
  return {
    'city_label': today?.cityLabel ?? '',
    'hijri_label': today?.hijriLabel ?? '',
    'next_prayer_name': next?.name ?? 'افتح رفيق لتحديث المواقيت',
    'next_prayer_time': next == null ? '' : formatClock(next.time),
    'next_prayer_epoch': '${next?.time.millisecondsSinceEpoch ?? 0}',
    'remaining_text': next == null
        ? ''
        : formatRemainingShort(next.time.difference(now)),
    'today_prayers': todayLines,
    'upcoming_entries': entries,
    'widget_days_v2': buildWidgetDaysV2(days: days, now: now),
    'updated_label':
        'آخر تحديث ${formatClock(now)} – ${now.day}/${now.month}/${now.year}',
  };
}

/// مرحلة الويدجت 1: بيانات اليوم + 14 يوماً قادمة، كل مجموعة مربوطة
/// بتاريخها الفعلي لا بترتيبها. المفاتيح القديمة تبقى مكتوبة للرجوع
/// الآمن لنسخة أقدم، لكن مزود النسخة الجديدة لا يعرضها أبداً لأنها
/// لا تحمل تاريخ يومها وقد تعرض أمس كأنه اليوم.
const widgetStaleAfter = Duration(days: 3);

enum WidgetDataState {
  /// اليوم الحالي مغطى ببيانات كاملة ومزامنة ليست أقدم من الحد.
  valid,

  /// اليوم مغطى ومواقيته حقيقية لتاريخه، لكن آخر مزامنة أقدم من
  /// الحد المعلن (أو طابعها مستقبلي بساعة جهاز مضطربة): تُعرض
  /// موسومة بآخر تحديث لأن الموقع/الإعدادات قد تكون تغيرت.
  staleUsable,

  /// اليوم غير مغطى أو البيانات مفقودة/تالفة: رسالة فتح فقط،
  /// بلا اسم صلاة ولا متبقٍ ولا مواقيت يوم سابق.
  expired,
}

String _widgetDateKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

bool _completeWidgetDay(DayPrayers day) {
  if (day.prayers.length != PrayerKey.values.length) return false;
  final keys = day.prayers.map((p) => p.key).toSet();
  if (keys.length != PrayerKey.values.length) return false;
  DateTime? previous;
  for (final key in PrayerKey.values) {
    final time = day.prayerOf(key)!.time;
    if (_widgetDateKey(time) != _widgetDateKey(day.date)) return false;
    if (previous != null && !time.isAfter(previous)) return false;
    previous = time;
  }
  return true;
}

String buildWidgetDaysV2({required List<DayPrayers> days, required DateTime now}) {
  final byDate = <String, DayPrayers>{};
  for (final day in days) {
    if (!_completeWidgetDay(day)) continue;
    byDate.putIfAbsent(_widgetDateKey(day.date), () => day);
  }
  final dates = byDate.keys.toList()..sort();
  return jsonEncode({
    'v': 2,
    'syncedAt': now.millisecondsSinceEpoch,
    'city': dates.isEmpty ? '' : byDate[dates.first]!.cityLabel,
    // وسم التحديث بداخل v2 نفسه: العرض مفتاح واحد، فلا وسم من
    // مزامنة ومواقيت من أخرى عند قتل منتصف كتابة.
    'updated':
        'آخر تحديث ${formatClock(now)} – ${now.day}/${now.month}/${now.year}',
    'days': [
      for (final date in dates)
        {
          'date': date,
          'hijri': byDate[date]!.hijriLabel ?? '',
          'prayers': [
            for (final key in PrayerKey.values)
              {
                'k': key.name,
                'n': key.arabicName,
                'e': byDate[date]!.prayerOf(key)!.time.millisecondsSinceEpoch,
                'c': formatClock(byDate[date]!.prayerOf(key)!.time),
                'o': key.isObligatory ? 1 : 0,
              },
          ],
        },
    ],
  });
}

/// مرآة Dart نقية لمنطق مزود Kotlin نفسه، حتى يُختبر اختيار اليوم
/// والحالة آلياً؛ صيغة JSON هي العقد المشترك بين الطرفين.
({WidgetDataState state, String? date, String? nextName, int? nextEpoch, String todayLines, String hijri, String updated})
resolveWidgetDaysV2(String? raw, DateTime now, {int? timezoneChangedAt}) {
  const expired = (
    state: WidgetDataState.expired,
    date: null,
    nextName: null,
    nextEpoch: null,
    todayLines: '',
    hijri: '',
    updated: '',
  );
  if (raw == null || raw.isEmpty) return expired;
  final Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return expired;
  }
  if (decoded is! Map || decoded['v'] != 2 || decoded['days'] is! List) {
    return expired;
  }
  final syncedAt = decoded['syncedAt'];
  if (syncedAt is! int) return expired;
  // سفر/تغيّر منطقة بعد المزامنة: ساعات منطقة المزامنة ومدينتها قد
  // لا تعودان مدينته، وإزاحة صغيرة كانت ستمر «صالحة». منتهية صادقة
  // حتى فتح التطبيق وإعادة المزامنة بطابع أحدث من علم التغيّر.
  if (timezoneChangedAt != null && timezoneChangedAt > syncedAt) {
    return expired;
  }
  final validDays = <String, Map>{};
  for (final day in decoded['days'] as List) {
    if (day is! Map || day['date'] is! String || day['prayers'] is! List) continue;
    final prayers = day['prayers'] as List;
    if (prayers.length != PrayerKey.values.length) continue;
    var ok = true;
    int? previous;
    final keys = <String>{};
    for (final prayer in prayers) {
      if (prayer is! Map ||
          prayer['k'] is! String ||
          prayer['n'] is! String ||
          prayer['e'] is! int ||
          prayer['c'] is! String ||
          prayer['o'] is! int) {
        ok = false;
        break;
      }
      keys.add(prayer['k'] as String);
      final epoch = prayer['e'] as int;
      if (_widgetDateKey(DateTime.fromMillisecondsSinceEpoch(epoch)) != day['date'] ||
          (previous != null && epoch <= previous)) {
        ok = false;
        break;
      }
      previous = epoch;
    }
    if (ok && keys.length == PrayerKey.values.length) {
      validDays.putIfAbsent(day['date'] as String, () => day);
    }
  }
  final todayKey = _widgetDateKey(now);
  final today = validDays[todayKey];
  if (today == null) return expired;
  final age = now.millisecondsSinceEpoch - syncedAt;
  final state = (age < 0 || age > widgetStaleAfter.inMilliseconds)
      ? WidgetDataState.staleUsable
      : WidgetDataState.valid;
  // القادمة لليوم وغداً المتجاورين فقط: غداً تالف/غائب وبعد غد صالح
  // لا يعرض صلاة بعد غد كقادمة بمتبقٍ يتجاوز يوماً.
  final tomorrowKey =
      _widgetDateKey(DateTime(now.year, now.month, now.day + 1));
  final dates = [
    todayKey,
    if (validDays.containsKey(tomorrowKey)) tomorrowKey,
  ];
  Map? next;
  for (final date in dates) {
    for (final prayer in validDays[date]!['prayers'] as List) {
      final p = prayer as Map;
      if (p['o'] == 1 && (p['e'] as int) > now.millisecondsSinceEpoch) {
        next = p;
        break;
      }
    }
    if (next != null) break;
  }
  return (
    state: state,
    date: todayKey,
    nextName: next?['n'] as String?,
    nextEpoch: next?['e'] as int?,
    todayLines: (today['prayers'] as List)
        .map((p) => '${(p as Map)['n']}  ${p['c']}')
        .join('\n'),
    hijri: today['hijri'] as String? ?? '',
    updated: decoded['updated'] as String? ?? '',
  );
}

/// قرار مزامنة الإشعارات (E5). قاعدة صارمة: فشل الجلب أو البيانات
/// التجريبية لا يلمس الإشعارات ولا الويدجت أبداً — آخر جدول صالح
/// مجدول يبقى شغالاً كما هو، فتجربة مدينة جديدة أثناء عطل سيرفر
/// لا تمسح أذاناً مثبتاً. الإلغاء الكلي لتعطيل المستخدم الصريح
/// لكل شيء فقط (إشعارات الصلاة وتذكيرا الأذكار معاً).
enum PrayerSyncAction {
  /// بيانات فعلية: مزامنة خطة كاملة وتحديث الويدجت.
  syncPlan,

  /// بيانات تجريبية: لا مساس بإشعارات ولا ويدجت إطلاقاً.
  keepExisting,

  /// المستخدم عطّل كل شيء صراحة: إلغاء الإشعارات وحدها.
  cancelAllExplicitly,
}

PrayerSyncAction prayerSyncAction({
  required PrayerTimesSource source,
  required bool notificationsEnabled,
  required bool azkarMorningEnabled,
  required bool azkarEveningEnabled,
}) {
  if (!notificationsEnabled && !azkarMorningEnabled && !azkarEveningEnabled) {
    return PrayerSyncAction.cancelAllExplicitly;
  }
  if (source == PrayerTimesSource.demo) return PrayerSyncAction.keepExisting;
  return PrayerSyncAction.syncPlan;
}

/// سبب فشل التحديث بنص عربي صادق للواجهة — لا «لا يوجد اتصال» لكل شيء.
String prayerFailureReason(PrayerFetchFailure? failure) => switch (failure) {
  PrayerFetchFailure.serverError => 'خطأ في سيرفر المواقيت',
  PrayerFetchFailure.noConnection => 'لا يوجد اتصال بالإنترنت',
  null => 'تعذر تحديث المواقيت',
};

/// هل يستحق فشل طلب الشهر محاولة البديل اليومي؟ فقط إن ردّ السيرفر
/// بخطأ من جهته (5xx) أو ببيانات غير صالحة — أي أن الاتصال موجود
/// فعلاً. لا بديل عند انقطاع النت (31 طلباً فاشلاً بلا معنى) ولا عند
/// 429 (حد معدل: المزيد من الطلبات يزيد الحظر).
bool prayerFallbackAllowed({
  required int? statusCode,
  required bool invalidResponse,
}) {
  if (invalidResponse) return true;
  if (statusCode == null) return false;
  return statusCode >= 500 && statusCode < 600;
}

/// تاريخ يوم بصيغة Aladhan لنقطة اليوم الواحد: DD-MM-YYYY.
String aladhanTimingsDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.year.toString().padLeft(4, '0')}';

/// كل تواريخ شهر، مرتبة — لبديل الجلب اليومي وللتحقق من اكتماله.
List<DateTime> datesOfMonth(int year, int month) {
  final count = DateTime(year, month + 1, 0).day;
  return [for (var day = 1; day <= count; day++) DateTime(year, month, day)];
}

/// هل غطت الأيام المجلوبة الشهر كله بلا نقص ولا تكرار؟ شهر بديل ناقص
/// لا يُقبل ولا يُخزن: مزامنة خطة ناقصة قد تلغي أذان يوم مفقود كان
/// مجدولاً صالحاً، فالرفض والرجوع للمحفوظ/التجريبي أسلم.
bool isCompleteMonth(List<DayPrayers> days, int year, int month) {
  final expected = datesOfMonth(year, month);
  if (days.length != expected.length) return false;
  final seen = <int>{};
  for (final day in days) {
    if (day.date.year != year || day.date.month != month) return false;
    if (!seen.add(day.date.day)) return false;
  }
  return seen.length == expected.length;
}

/// E7: الحالة الواحدة الصادقة التي تعرضها بطاقة جدولة الأذان.
/// لا حالة تقول «مجدول» وإشعارات النظام ممنوعة، و«متوقفة باختيار
/// المستخدم» لا تُلصق بفشل إذن، والمزامنة الناقصة لا تتنكر نجاحاً.
enum SyncDisplayStatus {
  /// المستخدم عطّل إشعارات الصلاة وتذكيرات الأذكار كلها صراحة.
  stoppedByUser,

  /// مواقيت تجريبية: آخر جدول صالح محفوظ كما هو (E5).
  demoData,

  /// إذن إشعارات النظام غير ممنوح: المنبهات قد تكون مجدولة لكن
  /// النظام يحجب الإشعار عند وقته، فالأذان لن يصل.
  permissionDenied,

  /// مزامنة E2 لم تثبت كل المستهدفات في المعلقة رغم محاولة ثانية.
  incomplete,

  /// سليمة بجدولة دقيقة على الوقت.
  okExact,

  /// سليمة لكن بجدولة تقريبية (منبه دقيق غير ممنوح).
  okInexact,
}

/// أولوية E7 المعتمدة: متوقفة باختيارك، فتجريبي (E5)، فإذن ممنوع،
/// فناقصة، فسليمة. الترتيب مهم: إذن ممنوع يخفي أي ادعاء جدولة،
/// وتعطيل المستخدم لا يُقرأ فشلاً.
SyncDisplayStatus syncDisplayStatus({
  required bool stoppedByUser,
  required bool skippedDemoData,
  required bool notificationsPermitted,
  required bool incomplete,
  required bool exactScheduling,
}) {
  if (stoppedByUser) return SyncDisplayStatus.stoppedByUser;
  if (skippedDemoData) return SyncDisplayStatus.demoData;
  if (!notificationsPermitted) return SyncDisplayStatus.permissionDenied;
  if (incomplete) return SyncDisplayStatus.incomplete;
  return exactScheduling
      ? SyncDisplayStatus.okExact
      : SyncDisplayStatus.okInexact;
}

/// E7: هل نطلب إذن الإشعارات عند أول تشغيل الآن؟ مرة واحدة فقط في
/// عمر التثبيت: لا طلب ثانٍ بعد رفض أو «ليس الآن»، ولا طلب والإذن
/// ممنوح، ولا طلب وإشعارات رفيق متوقفة باختيار المستخدم.
bool shouldRequestNotificationPermissionOnce({
  required bool requestedBefore,
  required bool notificationsPermitted,
  required bool notificationsEnabled,
}) => !requestedBefore && !notificationsPermitted && notificationsEnabled;

/// E8: لقطة أذونات النظام الثلاثة وقت فحص واحد.
class NotificationPermissionState {
  const NotificationPermissionState({
    required this.notifications,
    required this.exactAlarms,
    required this.dndPolicy,
  });

  final bool notifications;
  final bool exactAlarms;
  final bool dndPolicy;

  @override
  bool operator ==(Object other) =>
      other is NotificationPermissionState &&
      other.notifications == notifications &&
      other.exactAlarms == exactAlarms &&
      other.dndPolicy == dndPolicy;

  @override
  int get hashCode => Object.hash(notifications, exactAlarms, dndPolicy);
}

/// E8: فعل الاستئناف الواحد المسموح.
enum ResumePermissionAction {
  /// لا تغيّر يستحق شيئاً: لا مزامنة ولا شبكة ولا بطارية.
  none,

  /// تغيّر إذن الإشعارات وحده: المنبهات قائمة، تحديث عرض فقط.
  refreshDisplay,

  /// تغيّر منبه دقيق أو سحب سياسة DND: مزامنة E2 نفسها بمعرفات
  /// حتمية (استبدال لا تكرار)، وبالقناة الفعلية الصحيحة.
  resync,

  /// مُنحت سياسة DND والتجاوز مفعّل: إعادة بناء قناة التجاوز بعد
  /// ثبوت المنح ثم مزامنة. (المزامنة نفسها تضمن القناة بعلم دائم،
  /// فلا تُعاد قناة خصّصها المستخدم إلا عند انتقال حقيقي.)
  recreateDndAndResync,
}

/// E8: قرار نقي من لقطتين. الاستئناف العادي لا يفعل شيئاً أبداً؛
/// إعادة جدولة مئات المنبهات فقط عند تغيّر إذن حقيقي يمسّها.
/// سحب المنبه الدقيق يعامل كمنحه: أندرويد قد يلغي المنبهات الدقيقة
/// القائمة، فالمزامنة تضع تقريبية فوراً بدل فراغ صامت.
ResumePermissionAction resumePermissionAction({
  required NotificationPermissionState? before,
  required NotificationPermissionState after,
  required bool bypassDoNotDisturbEnabled,
  required bool schedulingEnabled,
}) {
  // أول لقطة أساس مقارنة فقط؛ مزامنة الفتح العادية عكست الحالة.
  if (before == null || before == after) return ResumePermissionAction.none;
  if (!schedulingEnabled) {
    return before.notifications != after.notifications
        ? ResumePermissionAction.refreshDisplay
        : ResumePermissionAction.none;
  }
  final dndChanged =
      bypassDoNotDisturbEnabled && before.dndPolicy != after.dndPolicy;
  if (dndChanged && after.dndPolicy) {
    return ResumePermissionAction.recreateDndAndResync;
  }
  if (before.exactAlarms != after.exactAlarms || dndChanged) {
    return ResumePermissionAction.resync;
  }
  return before.notifications != after.notifications
      ? ResumePermissionAction.refreshDisplay
      : ResumePermissionAction.none;
}
