import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rafiq/app/theme/app_theme.dart';
import 'package:rafiq/app/theme/colors.dart';
import 'package:rafiq/features/azkar/azkar_data.dart';
import 'package:rafiq/features/azkar/azkar_session_screen.dart';
import 'package:rafiq/features/friday/friday_theme.dart';
import 'package:rafiq/features/home/azkar_timeline.dart';
import 'package:rafiq/features/prayer/prayer_hero.dart';
import 'package:rafiq/features/prayer/prayer_models.dart';
import 'package:rafiq/features/prayer/widget_design_logic.dart';
import 'package:rafiq/shared/models/prayer_time.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// الواجهة الداخلية الجديدة: بطل الصورة، عزل العدّاد، الستة،
/// الجمعة، خط أذكار اليوم. المواقيت مصطنعة على نمط دمنهور
/// (السبت 19 ديسمبر 2026) — اختبار واجهة لا حساب مواقيت.
void main() {
  DayPrayers day(
    DateTime date, {
    PrayerTimesSource source = PrayerTimesSource.network,
    List<PrayerKey>? only,
  }) {
    final times = {
      PrayerKey.fajr: (5, 17),
      PrayerKey.sunrise: (6, 51),
      PrayerKey.dhuhr: (11, 55),
      PrayerKey.asr: (14, 41),
      PrayerKey.maghrib: (16, 59),
      PrayerKey.isha: (18, 23),
    };
    return DayPrayers(
      date: date,
      cityLabel: 'دمنهور',
      source: source,
      prayers: [
        for (final key in PrayerKey.values)
          if (only == null || only.contains(key))
            PrayerTime(
              key: key,
              time: DateTime(
                date.year,
                date.month,
                date.day,
                times[key]!.$1,
                times[key]!.$2,
              ),
            ),
      ],
    );
  }

  final saturday = DateTime(2026, 12, 19);
  final friday = DateTime(2026, 12, 18);
  DateTime at(DateTime d, int h, int m, [int s = 0]) =>
      DateTime(d.year, d.month, d.day, h, m, s);

  PrayerMoment momentAt(DateTime now,
      {DateTime? date, List<DayPrayers>? days}) {
    final today = day(date ?? saturday);
    return prayerMoment(days: days ?? [today], today: today, now: now);
  }

  Widget harness(
    Widget child, {
    ThemeData? theme,
    double textScale = 1,
  }) {
    return ProviderScope(
      child: MaterialApp(
        theme: theme ?? RafiqTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
          ),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: child!,
          ),
        ),
        home: Scaffold(
          body: ListView(padding: const EdgeInsets.all(16), children: [child]),
        ),
      ),
    );
  }

  Widget heroAndSix({
    required DateTime now,
    DateTime? date,
    PrayerTimesSource source = PrayerTimesSource.network,
    List<DayPrayers>? days,
    List<String> notes = const [],
    ValueNotifier<DateTime>? notifier,
  }) {
    final today = day(date ?? saturday, source: source);
    final allDays = days ?? [today];
    final data = PrayerDaysData(
      days: allDays,
      source: source,
      failure: source == PrayerTimesSource.network
          ? null
          : PrayerFetchFailure.noConnection,
    );
    final moment = prayerMoment(days: allDays, today: today, now: now);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PrayerPhotoHero(
          data: data,
          today: today,
          moment: moment,
          now: notifier ?? ValueNotifier(now),
          notes: notes,
        ),
        const SizedBox(height: 12),
        SixPrayersCard(today: today, moment: moment),
      ],
    );
  }

  String heroAsset(WidgetTester tester) {
    final images = tester.widgetList<Image>(find.byType(Image));
    return images.map((i) {
      final provider = i.image;
      // cacheWidth يلفّ الأصل في ResizeImage.
      return ((provider is ResizeImage ? provider.imageProvider : provider)
              as AssetImage)
          .assetName;
    }).singleWhere((name) => name.contains('hero_mosque'));
  }

  Container column(WidgetTester tester, String key) =>
      tester.widget<Container>(find.byKey(ValueKey('prayer-column-$key')));

  group('[آلي] منطق الفترة والتمييز', () {
    test('الصورة بحدود مواقيت اليوم، بنفس إسناد الويدجت', () {
      expect(momentAt(at(saturday, 4, 0)).sky, WidgetSky.night);
      expect(momentAt(at(saturday, 5, 17)).sky, WidgetSky.dawn);
      expect(momentAt(at(saturday, 6, 51)).sky, WidgetSky.day);
      expect(momentAt(at(saturday, 14, 41)).sky, WidgetSky.golden);
      expect(momentAt(at(saturday, 16, 59)).sky, WidgetSky.sunset);
      expect(momentAt(at(saturday, 18, 23)).sky, WidgetSky.night);
      expect(heroPhotoAsset(WidgetSky.day), contains('hero_mosque_day'));
      expect(heroPhotoAsset(WidgetSky.dawn), contains('hero_mosque_dawn'));
      expect(heroPhotoAsset(WidgetSky.night), contains('hero_mosque_night'));
      for (final warm in [
        WidgetSky.golden,
        WidgetSky.sunset,
        WidgetSky.friday
      ]) {
        expect(heroPhotoAsset(warm), contains('hero_mosque_sunset'));
      }
    });

    test('الجمعة دافئة نهاراً فقط، وفجرها وليلها كما هما', () {
      expect(FridayTheme.isFriday(friday), isTrue);
      expect(momentAt(at(friday, 9, 13), date: friday).sky, WidgetSky.friday);
      expect(momentAt(at(friday, 15, 30), date: friday).sky, WidgetSky.friday);
      expect(momentAt(at(friday, 5, 40), date: friday).sky, WidgetSky.dawn);
      expect(momentAt(at(friday, 21, 0), date: friday).sky, WidgetSky.night);
      expect(momentAt(at(saturday, 9, 13)).sky, isNot(WidgetSky.friday));
    });

    test('القادمة من اليوم مميزة، والماضية باهتة، والشروق ليست قادمة', () {
      final m = momentAt(at(saturday, 9, 13));
      expect(m.next!.prayer.key, PrayerKey.dhuhr);
      expect(m.highlighted, PrayerKey.dhuhr);
      expect(m.past, {PrayerKey.fajr, PrayerKey.sunrise});
      // قبل الشروق القادمة الظهر لا الشروق.
      expect(momentAt(at(saturday, 6, 0)).highlighted, PrayerKey.dhuhr);
    });

    test('فجر الغد لا يلوّن فجر اليوم ويُوسم غداً، والأبعد بتاريخه', () {
      final today = day(saturday);
      final tomorrow = day(DateTime(2026, 12, 20));
      final m = prayerMoment(
        days: [today, tomorrow],
        today: today,
        now: at(saturday, 20, 0),
      );
      expect(m.next!.prayer.key, PrayerKey.fajr);
      expect(m.highlighted, isNull);
      expect(m.past.length, 6);
      expect(nextDayBadge(m.next, saturday), 'غداً');

      final far = prayerMoment(
        days: [today, day(DateTime(2026, 12, 22))],
        today: today,
        now: at(saturday, 20, 0),
      );
      expect(nextDayBadge(far.next, saturday), '22/12');
    });

    test('لا قادمة ولا يوم ناقص: لا اختراع ولا انهيار', () {
      final none = momentAt(at(saturday, 23, 0));
      expect(none.next, isNull);
      expect(none.highlighted, isNull);
      expect(nextDayBadge(none.next, saturday), isNull);

      final partial = day(saturday, only: [PrayerKey.fajr, PrayerKey.dhuhr]);
      final m = prayerMoment(
        days: [partial],
        today: partial,
        now: at(saturday, 9, 0),
      );
      expect(m.sky, isNull, reason: 'فترة مجهولة ← تدرج زمردي لا تخمين');
    });

    test('بصمة الحدّ ثابتة بين الحدود وتتغير عند عبورها', () {
      final a = momentAt(at(saturday, 9, 13, 23)).signature;
      expect(momentAt(at(saturday, 9, 13, 24)).signature, a);
      expect(momentAt(at(saturday, 11, 54, 59)).signature, a);
      expect(momentAt(at(saturday, 11, 55, 1)).signature, isNot(a));
      expect(
        momentAt(at(saturday, 16, 58)).signature,
        isNot(momentAt(at(saturday, 17, 0)).signature),
      );
    });

    test('كاش بلا failure لا ملحوظة تعذر (E4)، وبفشل تظهر', () {
      PrayerDaysData data(PrayerTimesSource source, PrayerFetchFailure? f) =>
          PrayerDaysData(days: [day(saturday)], source: source, failure: f);
      expect(cacheFailureNote(data(PrayerTimesSource.cache, null)), isNull);
      expect(
        cacheFailureNote(
          data(PrayerTimesSource.cache, PrayerFetchFailure.noConnection),
        ),
        contains('لأن التحديث تعذر'),
      );
      expect(cacheFailureNote(data(PrayerTimesSource.network, null)), isNull);
      expect(cacheFailureNote(data(PrayerTimesSource.demo, null)), isNull);
    });

    test('أعمدة الستة: ستة ما اتسعت، و٣×٢ لضيق أو خط كبير', () {
      expect(sixPrayersColumns(316, 1), 6, reason: 'A52 تقريباً');
      expect(sixPrayersColumns(276, 1), 3, reason: 'شاشة ضيقة');
      expect(sixPrayersColumns(316, 1.3), 3, reason: 'خط نظام كبير');
      expect(sixPrayersColumns(316, 1.6), 3);
      expect(sixPrayersColumns(608, 1.3), 6);
    });

    test('خط الأذكار أقسام حقيقية قائمة، واقتراح الآن بحدود اليوم', () {
      for (final id in azkarTimelineIds) {
        final category = azkarCategoryById(id);
        expect(category, isNotNull, reason: id);
        expect(category!.items, isNotEmpty);
      }
      final today = day(saturday);
      expect(currentAzkarId(today, at(saturday, 4, 30)), 'wake');
      expect(currentAzkarId(today, at(saturday, 9, 13)), 'morning');
      expect(currentAzkarId(today, at(saturday, 13, 0)), 'after_prayer');
      expect(currentAzkarId(today, at(saturday, 15, 30)), 'evening');
      expect(currentAzkarId(today, at(saturday, 22, 0)), 'sleep');
      expect(currentAzkarId(null, at(saturday, 9, 13)), isNull);
    });

    test('الأصول موجودة وتحت الميزانية، ولا إصدار ولا مكتبة جديدة', () {
      var total = 0;
      for (final name in [
        'hero_mosque_dawn.webp',
        'hero_mosque_day.webp',
        'hero_mosque_night.webp',
        'hero_mosque_sunset.webp',
        for (final k in PrayerKey.values) ...[
          'prayer_ic_${k.name}.png',
          'prayer_ic_${k.name}_next.png',
        ],
      ]) {
        final file = File('assets/images/$name');
        expect(file.existsSync(), isTrue, reason: name);
        total += file.lengthSync();
      }
      // ميزانية معلنة: صور وأيقونات الواجهة كلها تحت 400KB.
      expect(total, lessThan(400000), reason: '$total بايت');
      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(pubspec, contains('- assets/images/'));
      expect(pubspec, contains('version: 2.0.19+28'));
    });
  });

  group('[محاكاة] واجهة حقيقية في اختبار ويدجت', () {
    testWidgets('نهاراً: صورة النهار، الظهر مميز، عدّاد بالثواني',
        (tester) async {
      await tester.pumpWidget(
        harness(heroAndSix(now: at(saturday, 9, 13, 23))),
      );
      await tester.pump();
      expect(heroAsset(tester), contains('hero_mosque_day'));
      expect(find.text('02:41:37'), findsOneWidget);
      expect(find.text('11:55 ص'), findsOneWidget);
      expect(column(tester, 'dhuhr').decoration, isNotNull);
      expect(column(tester, 'fajr').decoration, isNull);
      final opacity = tester.widget<Opacity>(
        find.descendant(
          of: find.byKey(const ValueKey('prayer-column-fajr')),
          matching: find.byType(Opacity),
        ),
      );
      expect(opacity.opacity, 0.5, reason: 'الماضية باهتة');
      expect(find.text('يوم الجمعة'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('عزل العدّاد حقيقي: الثواني لا تعيد البطل، والحدّ يعيده',
        (tester) async {
      final today = day(saturday);
      final notifier = ValueNotifier(at(saturday, 9, 13, 23));
      addTearDown(notifier.dispose);
      var builds = 0;
      await tester.pumpWidget(
        harness(
          PrayerBoundaryBuilder(
            now: notifier,
            signatureOf: (current) => prayerMoment(
              days: [today],
              today: today,
              now: current,
            ).signature,
            builder: (context, snapshot) {
              builds++;
              return heroAndSix(now: snapshot, notifier: notifier);
            },
          ),
        ),
      );
      await tester.pump();
      final initial = builds;
      expect(find.text('02:41:37'), findsOneWidget);

      notifier.value = at(saturday, 9, 13, 24);
      await tester.pump();
      expect(find.text('02:41:36'), findsOneWidget, reason: 'العدّاد حي');
      expect(builds, initial, reason: 'الصورة والبطاقات لم تُعاد');

      notifier.value = at(saturday, 11, 54, 59);
      await tester.pump();
      expect(find.text('00:00:01'), findsOneWidget);
      expect(builds, initial);

      notifier.value = at(saturday, 11, 55, 1);
      await tester.pump();
      expect(builds, initial + 1, reason: 'حدّ الظهر أعاد البناء مرة');
      expect(column(tester, 'asr').decoration, isNotNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('الجمعة نهاراً بشارة وصورة دافئة، وليلها بلا شارة',
        (tester) async {
      await tester.pumpWidget(
        harness(heroAndSix(now: at(friday, 9, 13), date: friday)),
      );
      await tester.pump();
      expect(find.text('يوم الجمعة'), findsOneWidget);
      expect(heroAsset(tester), contains('hero_mosque_sunset'));

      await tester.pumpWidget(
        harness(heroAndSix(now: at(friday, 21, 0), date: friday)),
      );
      await tester.pump();
      expect(find.text('يوم الجمعة'), findsNothing);
      expect(heroAsset(tester), contains('hero_mosque_night'));
    });

    testWidgets('بعد العشاء: فجر غداً موسوم وفجر اليوم غير ملوّن',
        (tester) async {
      final today = day(saturday);
      await tester.pumpWidget(
        harness(
          heroAndSix(
            now: at(saturday, 20, 0),
            days: [today, day(DateTime(2026, 12, 20))],
          ),
        ),
      );
      await tester.pump();
      expect(find.text('غداً'), findsOneWidget);
      expect(find.textContaining('القادمة: الفجر غداً'), findsOneWidget);
      expect(column(tester, 'fajr').decoration, isNull);
      expect(heroAsset(tester), contains('hero_mosque_night'));
    });

    testWidgets('تجريبي وكاش موسومان، ولا قادمة بلا عدّاد مخترع',
        (tester) async {
      await tester.pumpWidget(
        harness(
          heroAndSix(
            now: at(saturday, 9, 13),
            source: PrayerTimesSource.demo,
            notes: const ['ليست مواقيت فعلية'],
          ),
        ),
      );
      await tester.pump();
      expect(find.text('بيانات تجريبية'), findsOneWidget);
      expect(find.text('ليست مواقيت فعلية'), findsOneWidget);

      await tester.pumpWidget(
        harness(
          heroAndSix(
            now: at(saturday, 9, 13),
            source: PrayerTimesSource.cache,
          ),
        ),
      );
      await tester.pump();
      expect(find.text('مواقيت محفوظة'), findsOneWidget);

      await tester.pumpWidget(harness(heroAndSix(now: at(saturday, 23, 0))));
      await tester.pump();
      expect(find.textContaining('لتحديث المواقيت القادمة'), findsOneWidget);
      expect(find.text('00:00:00'), findsNothing);
    });

    testWidgets('داكن: الصورة تبقى والبطاقة زمردي عميق بخط عاجي',
        (tester) async {
      await tester.pumpWidget(
        harness(
          heroAndSix(now: at(saturday, 9, 13)),
          theme: RafiqTheme.dark(),
        ),
      );
      await tester.pump();
      expect(heroAsset(tester), contains('hero_mosque_day'));
      expect(RafiqTheme.dark().cardTheme.color, RafiqColors.nightCard);
      final asrName = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const ValueKey('prayer-column-asr')),
          matching: find.text('العصر'),
        ),
      );
      expect(asrName.style!.color, RafiqColors.creamText);

      await tester.pumpWidget(harness(heroAndSix(now: at(saturday, 9, 13))));
      // MaterialApp يحرّك انتقال الثيم؛ ننتظر نهايته قبل قراءة الألوان.
      await tester.pump(const Duration(milliseconds: 400));
      expect(RafiqTheme.light().cardTheme.color, RafiqColors.ivoryCard);
      final lightName = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const ValueKey('prayer-column-asr')),
          matching: find.text('العصر'),
        ),
      );
      expect(lightName.style!.color, RafiqColors.ink);
    });

    testWidgets('ضيق وخط كبير: لا فيض و«11:55 ص» ظاهرة', (tester) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (final scale in [1.0, 1.3, 1.6]) {
        await tester.pumpWidget(
          harness(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                heroAndSix(now: at(saturday, 9, 13, 23)),
                const SizedBox(height: 12),
                AzkarDayTimeline(
                  today: day(saturday),
                  now: ValueNotifier(at(saturday, 9, 13)),
                  onAllSections: () {},
                ),
              ],
            ),
            textScale: scale,
          ),
        );
        await tester.pump();
        expect(find.text('11:55 ص'), findsOneWidget, reason: 'خط $scale');
        expect(tester.takeException(), isNull, reason: 'خط $scale');
      }
    });

    testWidgets('خط الأذكار: بدء مباشر، عقدة تفتح جلستها، وكل الأقسام',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      var allSections = false;
      await tester.pumpWidget(
        harness(
          AzkarDayTimeline(
            today: day(saturday),
            now: ValueNotifier(at(saturday, 9, 13)),
            onAllSections: () => allSections = true,
          ),
        ),
      );
      await tester.pump();
      expect(find.text('أذكار اليوم'), findsOneWidget);
      expect(find.text('ابدأ أذكار الصباح'), findsOneWidget);
      expect(find.text('بعد الفجر حتى طلوع الشمس'), findsOneWidget);

      await tester.tap(find.text('كل الأقسام'));
      await tester.pump();
      expect(allSections, isTrue);

      await tester.tap(find.byKey(const ValueKey('azkar-node-sleep')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(AzkarSessionScreen), findsOneWidget);
      expect(
        tester
            .widget<AzkarSessionScreen>(find.byType(AzkarSessionScreen))
            .sessionId,
        'sleep',
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'عيب هاتف 20 ديسمبر: خط الأذكار بين الدوائر فقط، '
        'لا داخل دائرة ولا أيقونة ولا نص', (tester) async {
      // مقاس A52 تقريباً، وحالة لقطة الهاتف نفسها (ليل، النوم حالية).
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (final theme in [RafiqTheme.light(), RafiqTheme.dark()]) {
        await tester.pumpWidget(
          harness(
            AzkarDayTimeline(
              today: day(saturday),
              now: ValueNotifier(at(saturday, 22, 0)),
              onAllSections: () {},
            ),
            theme: theme,
          ),
        );
        await tester.pump(const Duration(milliseconds: 400));
        final mode = theme.brightness.name;
        final circles = [
          for (final id in azkarTimelineIds)
            tester.getRect(find.byKey(ValueKey('azkar-node-circle-$id'))),
        ]..sort((a, b) => a.left.compareTo(b.left));
        final segments = [
          for (var i = 0; i < 4; i++)
            tester.getRect(find.byKey(ValueKey('azkar-timeline-segment-$i'))),
        ]..sort((a, b) => a.left.compareTo(b.left));
        expect(circles, hasLength(5), reason: mode);
        for (var i = 0; i < segments.length; i++) {
          final segment = segments[i];
          expect(segment.width, greaterThan(0), reason: '$mode وصلة $i');
          // بين حافتي جارتيها بالضبط، لا تحت أي دائرة.
          expect(segment.left, greaterThanOrEqualTo(circles[i].right),
              reason: '$mode وصلة $i بعد دائرتها');
          expect(segment.right, lessThanOrEqualTo(circles[i + 1].left),
              reason: '$mode وصلة $i قبل التالية');
          expect(segment.center.dy, closeTo(circles[i].center.dy, 0.01),
              reason: '$mode وصلة $i على مركز الدوائر');
          for (final circle in circles) {
            expect(segment.overlaps(circle), isFalse,
                reason: '$mode وصلة $i لا تلمس دائرة');
          }
          for (final id in azkarTimelineIds) {
            final icon = tester.getRect(find.descendant(
              of: find.byKey(ValueKey('azkar-node-circle-$id')),
              matching: find.byType(Icon),
            ));
            expect(segment.overlaps(icon), isFalse,
                reason: '$mode وصلة $i لا تمر بأيقونة $id');
          }
          for (final label in const [
            'الاستيقاظ',
            'الصباح',
            'بعد الصلاة',
            'المساء',
            'النوم',
          ]) {
            expect(segment.overlaps(tester.getRect(find.text(label))), isFalse,
                reason: '$mode وصلة $i لا تمر بنص $label');
          }
        }
        expect(tester.takeException(), isNull, reason: mode);
      }
    });

    testWidgets('بلا مواقيت: الأقسام تعمل بلا تمييز مخمّن', (tester) async {
      await tester.pumpWidget(
        harness(
          AzkarDayTimeline(
            today: null,
            now: ValueNotifier(at(saturday, 9, 13)),
            onAllSections: () {},
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('azkar-node-morning')), findsOneWidget);
      expect(find.textContaining('ابدأ'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
