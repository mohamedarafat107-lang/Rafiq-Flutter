import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rafiq/core/storage/protected_record_store.dart';
import 'package:rafiq/core/storage/user_backup.dart';
import 'package:rafiq/features/prayer/prayer_models.dart';
import 'package:rafiq/features/ramadan/ramadan_logic.dart';
import 'package:rafiq/features/ramadan/ramadan_providers.dart';
import 'package:rafiq/shared/models/prayer_time.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// أساس رمضان: هجري جدولي بمراسيه الفعلية المعلنة (لا مزوّرة
/// لتطابق مصدرين مختلفين بيوم)، حال شهر 29/30، ختمة محمية لا
/// افتراضي فوق تلف، إمساكية لا يدخلها تجريبي، ومفاتيح نسخة جديدة
/// لا تكسر نسخة أو جورنال 2.0.19. أيام المواقيت هنا عيّنة اختبار
/// مصطنعة معلنة، ليست مواقيت دمنهور ولا تُعرض لأحد.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<SharedPreferences> seed(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(values);
    return SharedPreferences.getInstance();
  }

  group('الهجري الحسابي ومراسيه', () {
    test('[آلي] رمضان 1448 الاثنين 8 فبراير 2027، والرؤية تحرّكه', () {
      const ramadan = HijriDate(year: 1448, month: 9, day: 1);
      final start = gregorianFromHijri(ramadan);
      expect(start, DateTime(2027, 2, 8));
      expect(start.weekday, DateTime.monday);
      // الموجب = أُعلن متأخراً، فيبدأ متأخراً. دلالة واحدة موثقة.
      expect(gregorianFromHijri(ramadan, offsetDays: 1), DateTime(2027, 2, 9));
      expect(gregorianFromHijri(ramadan, offsetDays: -1), DateTime(2027, 2, 7));
      expect(hijriFromGregorian(DateTime(2027, 2, 8)), ramadan);
      expect(hijriFromGregorian(DateTime(2027, 2, 8), offsetDays: 1),
          const HijriDate(year: 1448, month: 8, day: 29),
          reason: 'إعلان متأخر بيوم: 8 فبراير ما زال شعبان');
    });

    test('[آلي] فرق Aladhan معلن لا مخفي: 10 رجب حسابياً لا 11', () {
      // لقطة عرفات 20 ديسمبر 2026 من Aladhan: 11 رجب 1448.
      // الجدولي المدني يعطي 10، وضبط -1 يطابق اللقطة. لا تزوير.
      expect(hijriFromGregorian(DateTime(2026, 12, 20)),
          const HijriDate(year: 1448, month: 7, day: 10));
      expect(hijriFromGregorian(DateTime(2026, 12, 20), offsetDays: -1),
          const HijriDate(year: 1448, month: 7, day: 11));
      expect(const HijriDate(year: 1448, month: 7, day: 10).label,
          '10 رجب 1448 هـ');
      expect(const HijriDate(year: 1448, month: 9, day: 1).monthName, 'رمضان');
    });

    test('[آلي] ذهاب وعودة عبر سنوات وإزاحات، وحدود شهور', () {
      var date = DateTime(2024, 1, 1);
      for (var i = 0; i < 200; i++) {
        for (final offset in [-2, -1, 0, 1, 2]) {
          final hijri = hijriFromGregorian(date, offsetDays: offset);
          expect(gregorianFromHijri(hijri, offsetDays: offset), date,
              reason: '$date offset=$offset');
          expect(hijri.day,
              inInclusiveRange(1, hijriMonthLength(hijri.year, hijri.month)));
        }
        date = DateTime(date.year, date.month, date.day + 37);
      }
      expect(hijriMonthLength(1448, 9), 30, reason: 'رمضان جدولياً 30 معلناً');
      expect(hijriMonthLength(1448, 8), 29);
      // ذو الحجة وحده يتغير بالكبيسة.
      expect(
        {for (var y = 1440; y < 1470; y++) hijriMonthLength(y, 12)},
        {29, 30},
      );
      expect(hijriFromGregorian(DateTime(2027, 2, 8, 23, 59)),
          hijriFromGregorian(DateTime(2027, 2, 8)),
          reason: 'الوقت لا يغيّر اليوم المدني');
    });
  });

  group('حال رمضان', () {
    test('[آلي] قبل: 50 يوماً من 20 ديسمبر، وأثناء وبعد بلا عيد مدّعى', () {
      final before = ramadanStatus(DateTime(2026, 12, 20, 23));
      expect(before.phase, RamadanPhase.before);
      expect(before.daysUntilStart, 50);
      expect(before.startDate, DateTime(2027, 2, 8));
      expect(before.monthLength, 30);
      expect(before.ramadanDay, isNull);
      expect(before.ramadanYear, 1448);
      expect(before.endDate, DateTime(2027, 3, 9));

      final first = ramadanStatus(DateTime(2027, 2, 8));
      expect(first.phase, RamadanPhase.during);
      expect(first.ramadanDay, 1);
      expect(first.daysUntilStart, 0);
      expect(ramadanStatus(DateTime(2027, 3, 9)).ramadanDay, 30);

      // شوال: يشير لرمضان التالي قبلاً، بقرار موثق، لا حالة معلّقة.
      final shawwal = ramadanStatus(DateTime(2027, 3, 10));
      expect(shawwal.hijri.month, 10);
      expect(shawwal.phase, RamadanPhase.before);
      expect(shawwal.ramadanYear, 1449);
      expect(shawwal.daysUntilStart, greaterThan(300));
      expect(shawwal.startDate.isAfter(DateTime(2027, 3, 10)), isTrue);
    });

    test('[آلي] إزاحة منتصف الشهر تتسق: اليوم والغرة معاً', () {
      final late = ramadanStatus(DateTime(2027, 2, 8), offsetDays: 1);
      expect(late.phase, RamadanPhase.before);
      expect(late.daysUntilStart, 1);
      expect(late.startDate, DateTime(2027, 2, 9));
      final during = ramadanStatus(DateTime(2027, 2, 20), offsetDays: 1);
      expect(during.ramadanDay, 12);
      expect(during.startDate, DateTime(2027, 2, 9));
    });

    test('[آلي] عشر أواخر ووترية في 30 و29، وقمر تزييني وصيام', () {
      RamadanStatus onDay(int day, {int length = 30}) => RamadanStatus(
            phase: RamadanPhase.during,
            hijri: HijriDate(year: 1448, month: 9, day: day),
            ramadanDay: day,
            daysUntilStart: 0,
            startDate: DateTime(2027, 2, 8),
            monthLength: length,
          );
      expect(onDay(20).isLastTen, isFalse);
      expect(onDay(21).isLastTen, isTrue);
      expect(onDay(21).isOddNight, isTrue);
      expect(onDay(22).isOddNight, isFalse);
      expect(onDay(29, length: 29).isOddNight, isTrue);
      expect(oddNights(30), [21, 23, 25, 27, 29]);
      expect(oddNights(29), [21, 23, 25, 27, 29]);
      expect(oddNights(28), [21, 23, 25, 27]);

      expect(moonIllumination(1, 30), 0);
      expect(moonIllumination(15, 30), greaterThan(0.98));
      expect(moonIllumination(30, 30), lessThan(0.02));
      expect(moonIllumination(8, 30), inInclusiveRange(0.3, 0.6));
      expect(moonIllumination(99, 29), moonIllumination(29, 29));
      expect(moonIllumination(1, 0), 0);

      final fajr = DateTime(2027, 2, 8, 5);
      final maghrib = DateTime(2027, 2, 8, 17);
      double p(DateTime now) =>
          fastingProgress(fajr: fajr, maghrib: maghrib, now: now);
      expect(p(DateTime(2027, 2, 8, 4)), 0);
      expect(p(DateTime(2027, 2, 8, 11)), 0.5);
      expect(p(maghrib), 1);
      expect(p(DateTime(2027, 2, 8, 20)), 1);
      expect(fastingProgress(fajr: maghrib, maghrib: fajr, now: fajr), 0);
    });
  });

  group('الختمة: منطق ومخزن', () {
    test('[آلي] أجزاء 1..30 فقط، وفكّ صارم، وبلا عقاب', () {
      var k = const KhatmaState();
      k = k.toggleJuz(1).toggleJuz(30).toggleJuz(0).toggleJuz(31);
      expect(k.completedJuz, {1, 30});
      expect(k.toggleJuz(1).completedJuz, {30}, reason: 'الإلغاء عادي');
      expect(KhatmaState.fromJson(k.withCurrentJuz(4).toJson()),
          k.withCurrentJuz(4));
      expect(
          KhatmaState.fromJson({
            'completedJuz': [1, 1]
          }),
          isNull);
      expect(
          KhatmaState.fromJson({
            'completedJuz': [31]
          }),
          isNull);
      expect(
          KhatmaState.fromJson({
            'completedJuz': ['1']
          }),
          isNull);
      expect(
          KhatmaState.fromJson({'completedJuz': [], 'currentJuz': 0}), isNull);
      expect(KhatmaState.fromJson({}), isNull);
    });

    test('[آلي] تقدم ينجو من جلسة جديدة، ولمستان سريعتان لا تتصارعان',
        () async {
      final prefs = await seed({});
      final c1 = ProviderContainer();
      addTearDown(c1.dispose);
      expect(await c1.read(khatmaProvider.future), const KhatmaState());
      final n = c1.read(khatmaProvider.notifier);
      await Future.wait([n.toggleJuz(1), n.toggleJuz(2), n.setCurrentJuz(3)]);
      expect(c1.read(khatmaProvider).value!.completedJuz, {1, 2});
      expect(prefs.containsKey('ramadan_khatma_record.pointer'), isTrue);

      final c2 = ProviderContainer();
      addTearDown(c2.dispose);
      final reloaded = await c2.read(khatmaProvider.future);
      expect(reloaded.completedJuz, {1, 2});
      expect(reloaded.currentJuz, 3);
    });

    test('[محاكاة] لمسة قبل اكتمال تحميل مؤخر لا تدهس المحفوظ', () async {
      final prefs = await seed({});
      final store = ProtectedRecordStore(
        recordKey: khatmaRecordKey,
        validate: (d) => KhatmaState.fromJson(d) != null,
      );
      await store.load();
      await store.save(const KhatmaState(completedJuz: {1}).toJson());

      final container = ProviderContainer(overrides: [
        khatmaProvider.overrideWith(() => KhatmaNotifier(
              prefsLoader: () async {
                await Future<void>.delayed(const Duration(milliseconds: 50));
                return prefs;
              },
            )),
      ]);
      addTearDown(container.dispose);
      container.read(khatmaProvider); // يبدأ تحميلاً مؤخراً
      await container.read(khatmaProvider.notifier).toggleJuz(5);
      expect(container.read(khatmaProvider).value!.completedJuz, {1, 5},
          reason: 'الفعل حُسب من المحفوظ بعد تحميله لا من فارغ');
    });

    test('[آلي] تلف بلا خانة صالحة: خطأ صريح وصفر كتابات', () async {
      final prefs = await seed({
        'ramadan_khatma_record.slot_a': '{"تالف":true}',
        'ramadan_khatma_record.pointer': 'a',
      });
      final before = {for (final k in prefs.getKeys()) k: prefs.get(k)};
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await expectLater(container.read(khatmaProvider.future),
          throwsA(isA<ProtectedRecordLoadException>()));
      await expectLater(container.read(khatmaProvider.notifier).toggleJuz(1),
          throwsA(anything));
      expect({for (final k in prefs.getKeys()) k: prefs.get(k)}, before,
          reason: 'لا افتراضي ولا كتابة فوق ما لم يُقرأ');
    });
  });

  group('ضبط الرؤية', () {
    test('[آلي] غائب صفر، ضبط محفوظ مقصور، ومستحيل لا يُصدَّق ولا يُدهس',
        () async {
      final prefs = await seed({});
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(await c.read(ramadanOffsetProvider.future), 0);
      await c.read(ramadanOffsetProvider.notifier).setOffset(5);
      expect(c.read(ramadanOffsetProvider).value, 2);
      expect(prefs.getInt(ramadanOffsetKey), 2);
      await c.read(ramadanOffsetProvider.notifier).setOffset(-1);
      expect(prefs.getInt(ramadanOffsetKey), -1);

      final bad = await seed({ramadanOffsetKey: 99});
      final c2 = ProviderContainer();
      addTearDown(c2.dispose);
      expect(await c2.read(ramadanOffsetProvider.future), 0);
      expect(bad.getInt(ramadanOffsetKey), 99, reason: 'التحميل لا يكتب أبداً');
    });
  });

  group('الإمساكية', () {
    DayPrayers day(DateTime d,
            {PrayerTimesSource source = PrayerTimesSource.cache,
            bool full = true}) =>
        DayPrayers(
          date: d,
          cityLabel: 'عيّنة اختبار',
          source: source,
          prayers: [
            PrayerTime(
                key: PrayerKey.fajr, time: DateTime(d.year, d.month, d.day, 5)),
            if (full)
              PrayerTime(
                  key: PrayerKey.maghrib,
                  time: DateTime(d.year, d.month, d.day, 17, 30)),
          ],
        );
    PrayerDaysData monthOf(int y, int m) => PrayerDaysData(
          source: PrayerTimesSource.cache,
          days: [
            for (var d = 1; d <= DateTime(y, m + 1, 0).day; d++)
              day(DateTime(y, m, d)),
          ],
        );

    test('[آلي] شهران حقيقيان: أيام رمضان وحدها كاملة مرتبة', () {
      final status = ramadanStatus(DateTime(2026, 12, 20));
      final imsakia =
          assembleImsakia(status, [monthOf(2027, 2), monthOf(2027, 3)]);
      expect(imsakia.isComplete, isTrue);
      expect(imsakia.days.length, 30);
      expect(imsakia.days.first.date, DateTime(2027, 2, 8));
      expect(imsakia.days.last.date, DateTime(2027, 3, 9));
      expect(imsakia.failureLabel, isNull);
      expect(imsakia.isDemo, isFalse);
      expect(imsakia.ramadanDayOf(DateTime(2027, 3, 9)), 30);
      expect(imsakia.ramadanDayOf(DateTime(2027, 2, 7)), isNull);
    });

    test('[آلي] تجريبي لا يدخل أبداً، وناقص يُقال ناقصاً، وفارغ بسبب', () {
      final status = ramadanStatus(DateTime(2026, 12, 20));
      final demo = PrayerDaysData(
        source: PrayerTimesSource.demo,
        failure: PrayerFetchFailure.noConnection,
        days: [day(DateTime(2027, 3, 1), source: PrayerTimesSource.demo)],
      );
      final partial = assembleImsakia(status, [monthOf(2027, 2), demo]);
      expect(partial.days.length, 21, reason: '8..28 فبراير حقيقية وحدها');
      expect(partial.days.any((d) => d.isDemo), isFalse);
      expect(partial.isDemo, isTrue);
      expect(partial.isComplete, isFalse);
      expect(partial.failureLabel, contains('21 من 30'));

      final empty = assembleImsakia(status, [demo]);
      expect(empty.days, isEmpty);
      expect(empty.failureLabel, contains('لا اتصال'));

      // يوم ناقص المغرب لا يصلح إفطاراً ولو كان حقيقي المصدر.
      final broken = assembleImsakia(status, [
        PrayerDaysData(source: PrayerTimesSource.cache, days: [
          day(DateTime(2027, 2, 8), full: false),
        ]),
      ]);
      expect(broken.days, isEmpty);
      expect(broken.failureLabel, isNotNull);
    });
  });

  group('النسخة الاحتياطية ومفاتيح رمضان', () {
    test('[آلي] ذهاب وعودة بأنواعها، والختمة تُقرأ من المسترجَع', () async {
      final source = await seed({});
      final store = ProtectedRecordStore(
        recordKey: khatmaRecordKey,
        validate: (d) => KhatmaState.fromJson(d) != null,
      );
      await store.load();
      await store.save(const KhatmaState(completedJuz: {1}).toJson());
      await store.save(
          const KhatmaState(completedJuz: {1, 2}, currentJuz: 3).toJson());
      await source.setInt(ramadanOffsetKey, -1);
      final exported = exportUserBackup(source);
      expect(exported.keyCount, 4);
      expect(exported.skipped, isEmpty);

      final target = await seed({});
      final result = await importUserBackup(target, exported.text);
      expect(result.ok, isTrue, reason: result.error ?? '');
      expect(target.get(ramadanOffsetKey), isA<int>());
      expect(target.getInt(ramadanOffsetKey), -1);
      final restored = ProtectedRecordStore(
        recordKey: khatmaRecordKey,
        validate: (d) => KhatmaState.fromJson(d) != null,
      );
      final record = await restored.load();
      expect(KhatmaState.fromJson(record!.data)!.completedJuz, {1, 2});
      expect(record.generation, 2, reason: 'الخانتان والمؤشر كما كانوا');
    });

    test('[آلي] نسخة 2.0.19 بلا رمضان لا تمسح ختمة اليوم', () async {
      final old = await seed({'tasbeeh_sound_v1': true});
      final oldText = exportUserBackup(old).text;
      final device = await seed({
        ramadanOffsetKey: 1,
        'ramadan_khatma_record.pointer': 'a',
        'ramadan_khatma_record.slot_a': '{"schemaVersion":1}',
      });
      final result = await importUserBackup(device, oldText);
      expect(result.ok, isTrue, reason: result.error ?? '');
      expect(device.getInt(ramadanOffsetKey), 1);
      expect(device.getString('ramadan_khatma_record.pointer'), 'a');
      expect(device.getBool('tasbeeh_sound_v1'), isTrue);
    });

    test('[محاكاة] جورنال 2.0.19 بـ17 مفتاحاً يُسترجَع، ورمضان لا يُلمس',
        () async {
      final prefs = await seed({'tasbeeh_sound_v1': true});
      // جورنال حالي تُنزع منه مفاتيح رمضان = ما كتبه الإصدار السابق.
      final journal = jsonDecode(importJournalTextForTesting(prefs))
          as Map<String, dynamic>;
      (journal['snapshot'] as Map<String, dynamic>)
          .removeWhere((k, _) => k.startsWith('ramadan_'));
      expect((journal['snapshot'] as Map).length, 17);
      await prefs.setString(userBackupJournalKey, jsonEncode(journal));
      // استيراد نصف منفذ ثم قتل، وختمة وُلدت بعد التحديث.
      await prefs.setBool('tasbeeh_sound_v1', false);
      await prefs.setInt(ramadanOffsetKey, -1);

      final recovery = await recoverPendingImport(prefs);
      expect(recovery.ok, isTrue, reason: recovery.error ?? '');
      expect(recovery.recovered, isTrue);
      expect(prefs.getBool('tasbeeh_sound_v1'), isTrue);
      expect(prefs.getInt(ramadanOffsetKey), -1,
          reason: 'جورنال قديم لا يلمس مفاتيح لم يعرفها');
      expect(prefs.containsKey(userBackupJournalKey), isFalse);
    });

    test('[آلي] ضبط رؤية بنوع خاطئ في نسخة يُرفض كاملاً', () async {
      final prefs = await seed({ramadanOffsetKey: 'يوم'});
      final exported = exportUserBackup(prefs);
      expect(exported.keyCount, 0);
      expect(exported.skipped.single.key, ramadanOffsetKey);
    });
  });
}
