import 'package:flutter_test/flutter_test.dart';
import 'package:rafiq/features/prayer/prayer_logic.dart';
import 'package:rafiq/features/prayer/prayer_models.dart';
import 'package:rafiq/shared/models/prayer_time.dart';

/// اختبارات منطق المرحلة السادسة (مواقيت/أذان/ويدجت) — دوال نقية فقط.
/// القيم المرجعية حُسبت مستقلاً بمرآة Python قبل كتابة هذا الملف
/// (31/31 حالة ناجحة في المرآة بنفس المدخلات).
void main() {
  DayPrayers sampleDay(int day, {int fajrMinute = 9}) {
    final date = DateTime(2026, 12, day);
    PrayerTime at(PrayerKey key, int hour, int minute) =>
        PrayerTime(key: key, time: DateTime(2026, 12, day, hour, minute));
    return DayPrayers(
      date: date,
      cityLabel: 'القاهرة',
      source: PrayerTimesSource.network,
      prayers: [
        at(PrayerKey.fajr, 5, fajrMinute),
        at(PrayerKey.sunrise, 6, 36),
        at(PrayerKey.dhuhr, 11, 49),
        at(PrayerKey.asr, 14, 38),
        at(PrayerKey.maghrib, 16, 56),
        at(PrayerKey.isha, 18, 19),
      ],
    );
  }

  List<DayPrayers> sampleDays(int count) => [
    for (var i = 0; i < count; i++) sampleDay(16 + i),
  ];

  group('تحويل مواقيت Aladhan', () {
    final date = DateTime(2026, 12, 16);
    test('وقت عادي ولاحقة منطقة زمنية', () {
      expect(parseAladhanTiming('05:09', date), DateTime(2026, 12, 16, 5, 9));
      expect(
        parseAladhanTiming('18:19 (EET)', date),
        DateTime(2026, 12, 16, 18, 19),
      );
    });
    test('صيغ غير صالحة ترجع null لا تخميناً', () {
      expect(parseAladhanTiming('25:00', date), isNull);
      expect(parseAladhanTiming('abc', date), isNull);
      expect(parseAladhanTiming(null, date), isNull);
    });
  });

  group('معاملات الطلب: طريقة ومذهب وtune', () {
    test('الافتراضي مصر 5 وشافعي 0 وبدون فروق', () {
      const settings = PrayerSettings();
      final query = aladhanCalendarQuery(settings);
      expect(query['method'], '5');
      expect(query['school'], '0');
      expect(query['tune'], '0,0,0,0,0,0,0,0,0');
      expect(query['latitude'], '30.044400');
      expect(query['longitude'], '31.235700');
    });
    test('حنفي 1 وفروق في مواضعها الصحيحة من tune', () {
      final settings = const PrayerSettings(
        school: 1,
      ).withTune(PrayerKey.fajr, 2).withTune(PrayerKey.maghrib, -1);
      final query = aladhanCalendarQuery(settings);
      expect(query['school'], '1');
      // Imsak,Fajr,Sunrise,Dhuhr,Asr,Maghrib,Sunset,Isha,Midnight
      expect(query['tune'], '0,2,0,0,0,-1,0,0,0');
    });
    test('الفروق تُحصر بين -30 و30', () {
      final settings = const PrayerSettings()
          .withTune(PrayerKey.isha, 99)
          .withTune(PrayerKey.asr, -99);
      expect(tuneParameter(settings), '0,0,0,0,-30,0,0,30,0');
    });
    test('27 محافظة وبصمة تتغير مع الإعدادات', () {
      expect(egyptianGovernorates.length, 27);
      const cairo = PrayerSettings();
      final alex = cairo.copyWith(governorateId: 'alexandria');
      expect(alex.effectiveLocation.label, 'الإسكندرية');
      expect(alex.timesFingerprint, isNot(cairo.timesFingerprint));
      final hanafi = cairo.copyWith(school: 1);
      expect(hanafi.timesFingerprint, isNot(cairo.timesFingerprint));
    });
    test('إعدادات JSON ذهاباً وعودة', () {
      final settings =
          const PrayerSettings(
                locationMode: LocationMode.gps,
                gpsLatitude: 30.1,
                gpsLongitude: 31.2,
                methodId: 3,
                school: 1,
              )
              .withTune(PrayerKey.dhuhr, 3)
              .withNotification(
                PrayerKey.fajr,
                const PrayerNotificationSetting(
                  enabled: true,
                  sound: AdhanSound.shortAlert,
                  preAlertMinutes: 30,
                ),
              );
      final restored = PrayerSettings.fromJson(settings.toJson());
      expect(restored.locationMode, LocationMode.gps);
      expect(restored.methodId, 3);
      expect(restored.school, 1);
      expect(restored.tuneFor(PrayerKey.dhuhr), 3);
      expect(
        restored.notificationFor(PrayerKey.fajr).sound,
        AdhanSound.shortAlert,
      );
      expect(restored.notificationFor(PrayerKey.fajr).preAlertMinutes, 30);
      expect(restored.timesFingerprint, settings.timesFingerprint);
    });
  });

  group('الصلاة القادمة عبر منتصف الليل', () {
    final days = [sampleDay(16), sampleDay(17, fajrMinute: 10)];
    test('قبل الفجر وقبل الظهر (الشروق لا يُحسب صلاة قادمة)', () {
      final beforeFajr = nextObligatoryPrayer(days, DateTime(2026, 12, 16, 4));
      expect(beforeFajr?.prayer.key, PrayerKey.fajr);
      expect(beforeFajr?.isTomorrow, isFalse);
      final afterFajr = nextObligatoryPrayer(
        days,
        DateTime(2026, 12, 16, 5, 30),
      );
      expect(afterFajr?.prayer.key, PrayerKey.dhuhr);
    });
    test('بعد العشاء فجر الغد من اليوم التالي', () {
      final next = nextObligatoryPrayer(days, DateTime(2026, 12, 16, 20));
      expect(next?.prayer.key, PrayerKey.fajr);
      expect(next?.prayer.time, DateTime(2026, 12, 17, 5, 10));
      expect(next?.isTomorrow, isTrue);
    });
    test('عند وقت الصلاة تماماً تنتقل للتالية، وانتهاء القائمة null', () {
      final atDhuhr = nextObligatoryPrayer(
        days,
        DateTime(2026, 12, 16, 11, 49),
      );
      expect(atDhuhr?.prayer.key, PrayerKey.asr);
      expect(nextObligatoryPrayer(days, DateTime(2026, 12, 17, 23)), isNull);
    });
  });

  group('تنسيق الساعة والعدّاد والمتبقي', () {
    test('ساعة عربية 12', () {
      expect(formatClock(DateTime(2026, 12, 16, 5, 9)), '5:09 ص');
      expect(formatClock(DateTime(2026, 12, 16, 12)), '12:00 م');
      expect(formatClock(DateTime(2026, 12, 16, 0, 5)), '12:05 ص');
    });
    test('عدّاد ومتبقي مختصر', () {
      expect(
        formatCountdown(const Duration(hours: 2, minutes: 15, seconds: 7)),
        '02:15:07',
      );
      expect(formatCountdown(const Duration(seconds: -5)), '00:00:00');
      expect(
        formatRemainingShort(const Duration(hours: 2, minutes: 15)),
        'متبقي 2:15',
      );
      expect(
        formatRemainingShort(const Duration(minutes: 45)),
        'متبقي 45 دقيقة',
      );
      expect(formatRemainingShort(const Duration(seconds: 30)), 'الآن');
    });
  });

  group('خطة جدولة الإشعارات كحساب أوقات', () {
    final now = DateTime(2026, 12, 16, 4);
    test('الافتراضي: 75 أذاناً + 30 تذكير أذكار بأوقات محفوظة', () {
      final plan = buildNotificationPlan(
        days: sampleDays(15),
        settings: const PrayerSettings(),
        azkar: const AzkarReminderPlan(
          morningEnabled: true,
          eveningEnabled: true,
        ),
        now: now,
      );
      expect(plan.length, 105);
      expect(plan.first.kind, PlannedNotificationKind.prayerTime);
      expect(plan.first.prayerKey, PrayerKey.fajr);
      expect(plan.first.sound, AdhanSound.fullAdhan);
      // E2: معرفات حتمية ثابتة لا تسلسلية من 100.
      expect(
        plan.first.id,
        deterministicNotificationId(
          anchorDate: DateTime(2026, 12, 16),
          kind: PlannedNotificationKind.prayerTime,
          prayerKey: PrayerKey.fajr,
        ),
      );
      expect(
        plan.every((item) => isDeterministicNotificationId(item.id)),
        isTrue,
      );
      expect(plan.map((item) => item.id).toSet().length, plan.length);
      expect(
        plan.where((item) => item.prayerKey == PrayerKey.sunrise),
        isEmpty,
      );
    });
    test('فجر خاص: تنبيه مبكر وصوت مستقل وإقامة، وشروق بلا أذان كامل', () {
      final settings = const PrayerSettings()
          .withNotification(
            PrayerKey.fajr,
            const PrayerNotificationSetting(
              enabled: true,
              sound: AdhanSound.shortAlert,
              preAlertMinutes: 30,
              iqamaEnabled: true,
              iqamaMinutes: 20,
            ),
          )
          .withNotification(
            PrayerKey.sunrise,
            const PrayerNotificationSetting(
              enabled: true,
              sound: AdhanSound.fullAdhan,
              iqamaEnabled: true,
            ),
          )
          .withNotification(
            PrayerKey.isha,
            const PrayerNotificationSetting(
              enabled: false,
              sound: AdhanSound.fullAdhan,
            ),
          );
      final plan = buildNotificationPlan(
        days: sampleDays(15),
        settings: settings,
        azkar: const AzkarReminderPlan(),
        now: now,
      );
      final fajr = plan
          .where((item) => item.prayerKey == PrayerKey.fajr)
          .toList();
      expect(fajr[0].kind, PlannedNotificationKind.preAlert);
      expect(fajr[0].when, DateTime(2026, 12, 16, 4, 39));
      expect(fajr[1].when, DateTime(2026, 12, 16, 5, 9));
      expect(fajr[1].sound, AdhanSound.shortAlert);
      expect(fajr[2].kind, PlannedNotificationKind.iqama);
      expect(fajr[2].when, DateTime(2026, 12, 16, 5, 29));
      final sunrise = plan
          .where((item) => item.prayerKey == PrayerKey.sunrise)
          .toList();
      expect(sunrise.first.sound, AdhanSound.shortAlert);
      expect(
        sunrise.where((item) => item.kind == PlannedNotificationKind.iqama),
        isEmpty,
      );
      expect(plan.where((item) => item.prayerKey == PrayerKey.isha), isEmpty);
    });
    test('المفتاح العام يوقف الصلاة ويبقي الأذكار، والماضي يُستبعد', () {
      final plan = buildNotificationPlan(
        days: sampleDays(15),
        settings: const PrayerSettings(notificationsEnabled: false),
        azkar: const AzkarReminderPlan(morningEnabled: true),
        now: now,
      );
      expect(plan.length, 15);
      expect(
        plan.every((item) => item.kind == PlannedNotificationKind.azkarMorning),
        isTrue,
      );
      final later = buildNotificationPlan(
        days: sampleDays(15),
        settings: const PrayerSettings(),
        azkar: const AzkarReminderPlan(),
        now: DateTime(2026, 12, 16, 12),
      );
      expect(later.first.prayerKey, PrayerKey.asr);
    });
    test('أقصى إعدادات دون حد 500 منبه', () {
      var settings = const PrayerSettings();
      for (final key in PrayerKey.values) {
        settings = settings.withNotification(
          key,
          const PrayerNotificationSetting(
            enabled: true,
            sound: AdhanSound.fullAdhan,
            preAlertMinutes: 10,
            iqamaEnabled: true,
          ),
        );
      }
      final plan = buildNotificationPlan(
        days: sampleDays(15),
        settings: settings,
        azkar: const AzkarReminderPlan(
          morningEnabled: true,
          eveningEnabled: true,
        ),
        now: now,
      );
      expect(plan.length, lessThan(500));
      expect(plan.length, 285);
    });
  });

  group('بيانات الويدجت', () {
    test('بعد العشاء القادمة فجر الغد وقائمة قادمة قابلة للتقدم ذاتياً', () {
      final data = buildWidgetData(
        days: [sampleDay(16), sampleDay(17)],
        now: DateTime(2026, 12, 16, 20),
      );
      expect(data['next_prayer_name'], 'الفجر');
      expect(data['next_prayer_time'], '5:09 ص');
      expect(data['remaining_text'], 'متبقي 9:09');
      expect(data['city_label'], 'القاهرة');
      final entries = data['upcoming_entries']!.split(';');
      expect(entries.first, startsWith('الفجر|'));
      expect(entries.first, endsWith('|5:09 ص'));
      expect(data['today_prayers'], contains('الشروق  6:36 ص'));
    });
    test('بلا أيام قادمة رسالة تحديث لا مواقيت مخترعة', () {
      final data = buildWidgetData(
        days: [sampleDay(16)],
        now: DateTime(2026, 12, 16, 23),
      );
      expect(data['next_prayer_name'], 'افتح رفيق لتحديث المواقيت');
      expect(data['upcoming_entries'], '');
    });
  });
}
