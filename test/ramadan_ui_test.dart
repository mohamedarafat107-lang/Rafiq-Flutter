import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rafiq/app/theme/app_theme.dart';
import 'package:rafiq/features/prayer/prayer_hero.dart';
import 'package:rafiq/features/prayer/prayer_models.dart';
import 'package:rafiq/features/prayer/prayer_providers.dart';
import 'package:rafiq/features/ramadan/ramadan_logic.dart';
import 'package:rafiq/features/ramadan/ramadan_providers.dart';
import 'package:rafiq/features/ramadan/ramadan_scene.dart';
import 'package:rafiq/features/ramadan/ramadan_screen.dart';
import 'package:rafiq/shared/models/prayer_time.dart';

/// شاشة رمضان ومشهدها: قبل/أثناء، صدق التاريخ والمواقيت، ختمة
/// بلا عقاب، إمساكية حقيقية، عشر أواخر، وعزل العدّاد عن المشهد.
///
/// المواقيت هنا مصطنعة على نمط فبراير في مصر (فجر 5:10، مغرب
/// 17:45) — اختبار واجهة لا حساب مواقيت، والتواريخ الهجرية من
/// `ramadan_logic.dart` نفسه لا مفترضة: غرة 1448 الحسابية
/// الاثنين 8 فبراير 2027، فـ19 فبراير يوم 12 و27 فبراير يوم 20.
///
/// حدّ صادق: لا قياس إطارات A52 هنا ولا ادعاء سلاسة هاتف؛ المثبت
/// محلياً هو أن الثانية لا تعيد المشهد ولا الختمة (هوية الويدجت)،
/// وأن صفوف الإمساكية كسولة، وأن لا بلور حيّاً في الشجرة.
void main() {
  DayPrayers day(
    DateTime date, {
    PrayerTimesSource source = PrayerTimesSource.network,
  }) {
    final times = {
      PrayerKey.fajr: (5, 10),
      PrayerKey.sunrise: (6, 35),
      PrayerKey.dhuhr: (12, 5),
      PrayerKey.asr: (15, 15),
      PrayerKey.maghrib: (17, 45),
      PrayerKey.isha: (19, 5),
    };
    return DayPrayers(
      date: DateTime(date.year, date.month, date.day),
      cityLabel: 'دمنهور',
      source: source,
      prayers: [
        for (final key in PrayerKey.values)
          PrayerTime(
            key: key,
            time: DateTime(date.year, date.month, date.day, times[key]!.$1,
                times[key]!.$2),
          ),
      ],
    );
  }

  final before = DateTime(2026, 12, 20);
  final ramadan12 = DateTime(2027, 2, 19);
  DateTime at(DateTime d, int h, int m, [int s = 0]) =>
      DateTime(d.year, d.month, d.day, h, m, s);
  DateTime plusDays(DateTime d, int days) =>
      DateTime(d.year, d.month, d.day + days);

  RamadanImsakia fullImsakia(RamadanStatus status) => RamadanImsakia(
        days: [
          for (var i = 0; i < status.monthLength; i++)
            day(plusDays(status.startDate, i)),
        ],
        isDemo: false,
        failureLabel: null,
        startDate: status.startDate,
        monthLength: status.monthLength,
      );

  Future<void> pumpBody(
    WidgetTester tester, {
    required DateTime now,
    ValueNotifier<DateTime>? notifier,
    int offsetDays = 0,
    DayPrayers? today,
    DayPrayers? tomorrow,
    bool withPrayers = true,
    bool prayersLoading = false,
    AsyncValue<KhatmaState> khatma = const AsyncData(KhatmaState()),
    AsyncValue<RamadanImsakia>? imsakia,
    ValueChanged<int>? onOffsetChanged,
    ValueChanged<int>? onToggleJuz,
    ValueChanged<int?>? onCurrentJuz,
    bool dark = true,
    double textScale = 1,
    double height = 9000,
  }) async {
    tester.view.physicalSize = Size(360, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final status = ramadanStatus(now, offsetDays: offsetDays);
    await tester.pumpWidget(
      MaterialApp(
        theme: dark ? RafiqTheme.dark() : RafiqTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child:
              Directionality(textDirection: TextDirection.rtl, child: child!),
        ),
        home: Scaffold(
          body: RamadanScreenBody(
            status: status,
            offsetDays: offsetDays,
            onOffsetChanged: onOffsetChanged ?? (_) {},
            now: notifier ?? ValueNotifier(now),
            today: withPrayers ? today ?? day(now) : null,
            tomorrow: withPrayers ? tomorrow ?? day(plusDays(now, 1)) : null,
            prayersLoading: prayersLoading,
            khatma: khatma,
            onToggleJuz: onToggleJuz ?? (_) {},
            onCurrentJuz: onCurrentJuz ?? (_) {},
            imsakia: imsakia ?? AsyncData(fullImsakia(status)),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  group('المشهد مرسوماً: قمر وفانوس وكلمات', () {
    test('الهلال في جهته، والبدر كامل، والمظلم فارغ', () {
      const rect = Rect.fromLTWH(0, 0, 100, 100);
      final crescent = ramadanMoonLitPath(rect, 0.08, waxing: true);
      expect(crescent.getBounds().right, closeTo(100, 0.01),
          reason: 'نور النصف الأول يميناً');
      expect(crescent.getBounds().left, greaterThanOrEqualTo(49.9));
      final waning = ramadanMoonLitPath(rect, 0.08, waxing: false);
      expect(waning.getBounds().left, closeTo(0, 0.01),
          reason: 'ونور الثاني يساراً');
      expect(waning.getBounds().right, lessThanOrEqualTo(50.1));
      final full = ramadanMoonLitPath(rect, 1, waxing: true);
      expect(full.getBounds().width, closeTo(100, 0.01));
      final gibbous = ramadanMoonLitPath(rect, 0.8, waxing: true);
      expect(gibbous.getBounds().left, lessThan(50),
          reason: 'الأحدب يتجاوز المنتصف');
      expect(ramadanMoonLitPath(rect, 0, waxing: true).getBounds().isEmpty,
          isTrue);
      expect(ramadanMoonLitPath(rect, 2, waxing: true).getBounds().width,
          closeTo(100, 0.01),
          reason: 'خارج النطاق يُقصّ لا يكسر');
    });

    test('توهج الفانوس رتيب من خافت حيّ إلى كامل عند المغرب', () {
      expect(ramadanLanternGlow(0), closeTo(0.18, 0.001));
      expect(ramadanLanternGlow(1), closeTo(1, 0.001));
      expect(ramadanLanternGlow(-1), ramadanLanternGlow(0));
      expect(ramadanLanternGlow(2), ramadanLanternGlow(1));
      var previous = 0.0;
      for (var i = 0; i <= 20; i++) {
        final glow = ramadanLanternGlow(i / 20);
        expect(glow, greaterThanOrEqualTo(previous));
        previous = glow;
      }
      // أغلب الاشتعال قرب المغرب لا في أول اليوم.
      expect(ramadanLanternGlow(1) - ramadanLanternGlow(0.75),
          greaterThan(ramadanLanternGlow(0.25) - ramadanLanternGlow(0)));
    });

    test('عربية الأيام وضبط الرؤية بلا رقم مجرد', () {
      expect(ramadanDaysWord(1), 'يوم واحد');
      expect(ramadanDaysWord(2), 'يومان');
      expect(ramadanDaysWord(7), 'أيام');
      expect(ramadanDaysWord(50), 'يوماً');
      expect(ramadanOffsetLabel(0), 'كما هو حسابياً');
      expect(ramadanOffsetLabel(1), 'أُعلن متأخراً بيوم');
      expect(ramadanOffsetLabel(-1), 'أُعلن مبكراً بيوم');
      expect(ramadanGregorianLabel(DateTime(2027, 2, 8)),
          'الاثنين، 8 فبراير 2027');
    });

    testWidgets('خط التقدّم الذهبي مرئي فعلاً لا بارتفاع صفر', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 200,
                child: RamadanHairlineProgress(
                  value: 0.5,
                  trackColor: Colors.grey,
                  fillColor: Colors.amber,
                ),
              ),
            ),
          ),
        ),
      );
      final fill = find
          .byWidgetPredicate((w) => w is ColoredBox && w.color == Colors.amber);
      expect(tester.getSize(fill), const Size(100, 3));
    });
  });

  group('قبل رمضان', () {
    testWidgets('عدّاد فلكي معلن غير رسمي، وقمر تزييني، وضبط رؤية',
        (tester) async {
      int? chosen;
      await pumpBody(
        tester,
        now: at(before, 21, 0),
        withPrayers: false,
        onOffsetChanged: (value) => chosen = value,
      );
      expect(find.text('رمضان يقترب'), findsOneWidget);
      expect(find.text('50'), findsOneWidget);
      expect(find.text('يوماً'), findsOneWidget);
      expect(find.textContaining('الاثنين، 8 فبراير 2027'), findsWidgets);
      expect(find.textContaining('ليست إعلاناً رسمياً'), findsOneWidget);
      expect(find.textContaining('وقد يكون 29'), findsOneWidget);
      expect(find.textContaining('ليس رصداً ولا دليل رؤية'), findsOneWidget);
      expect(find.textContaining('10 رجب 1448 هـ حسابياً'), findsOneWidget);
      final stars = tester.widget<RamadanStars>(find.byType(RamadanStars));
      expect(stars.monthLength, 30);
      expect(stars.currentDay, isNull);
      expect(find.byType(BackdropFilter), findsNothing,
          reason: 'لا بلور حيّ على A52');
      final images = tester.widgetList<Image>(find.byType(Image));
      String? assetOf(ImageProvider provider) => switch (provider) {
            // cacheWidth يلفّ الأصل في ResizeImage.
            ResizeImage(:final imageProvider) => assetOf(imageProvider),
            AssetImage(:final assetName) => assetName,
            _ => null,
          };
      expect(
        images.any((image) => assetOf(image.image) == ramadanSceneAsset),
        isTrue,
        reason: 'المشهد الملكي خلفية ثابتة',
      );

      expect(find.text('كما هو حسابياً'), findsOneWidget);
      await tester.tap(find.text('يوم أتأخر'));
      expect(chosen, 1);
      await tester.tap(find.text('يوم أبكر'));
      expect(chosen, -1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ضبط +1 يحرّك العدّاد والغرة معاً ويُقال بلغة الإعلان',
        (tester) async {
      await pumpBody(tester,
          now: at(before, 21, 0), offsetDays: 1, withPrayers: false);
      expect(find.text('51'), findsOneWidget);
      expect(find.text('أُعلن متأخراً بيوم'), findsOneWidget);
      expect(find.textContaining('9 فبراير 2027'), findsWidgets);
      expect(find.text('رجوع للحسابي'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('أثناء رمضان', () {
    testWidgets('يوم وقمر ونجوم وفانوس وعدّاد إفطار من مغرب حقيقي',
        (tester) async {
      await pumpBody(tester, now: at(ramadan12, 16, 20, 24));
      expect(find.text('12 رمضان'), findsWidgets);
      expect(find.textContaining('1448 هـ'), findsOneWidget);
      expect(find.textContaining('دمنهور'), findsOneWidget);
      expect(find.text('المتبقّي على الإفطار'), findsOneWidget);
      expect(find.text('01:24:36'), findsOneWidget);
      expect(find.text('5:45 م'), findsWidgets, reason: 'مغرب اليوم فعلاً');
      expect(find.text('فجر غداً'), findsOneWidget);
      final stars = tester.widget<RamadanStars>(find.byType(RamadanStars));
      expect(stars.currentDay, 12);
      expect(stars.monthLength, 30);
      final moon = tester.widget<RamadanMoon>(find.byType(RamadanMoon));
      expect(moon.illumination, moonIllumination(12, 30));
      expect(moon.waxing, isTrue);
      final lantern =
          tester.widget<RamadanLantern>(find.byType(RamadanLantern));
      expect(lantern.glow, greaterThan(0.75),
          reason: 'قرب المغرب الفانوس منوّر');
      expect(tester.takeException(), isNull);
    });

    testWidgets('عزل العدّاد حقيقي: الثانية لا تعيد المشهد ولا الختمة',
        (tester) async {
      final notifier = ValueNotifier(at(ramadan12, 16, 20, 24));
      addTearDown(notifier.dispose);
      await pumpBody(tester, now: notifier.value, notifier: notifier);
      expect(find.text('01:24:36'), findsOneWidget);
      final moon = tester.widget(find.byType(RamadanMoon));
      final stars = tester.widget(find.byType(RamadanStars));
      final grid = tester.widget(find.byType(GridView));
      final arch = tester.widget(find.byType(RamadanArchFrame));

      notifier.value = at(ramadan12, 16, 20, 25);
      await tester.pump();
      expect(find.text('01:24:35'), findsOneWidget, reason: 'العدّاد حيّ');
      expect(identical(tester.widget(find.byType(RamadanMoon)), moon), isTrue,
          reason: 'القمر لم يُعد بناؤه');
      expect(
          identical(tester.widget(find.byType(RamadanStars)), stars), isTrue);
      expect(identical(tester.widget(find.byType(GridView)), grid), isTrue,
          reason: 'الختمة لم تُعد');
      expect(identical(tester.widget(find.byType(RamadanArchFrame)), arch),
          isTrue);

      // حدّ المغرب وحده يبدّل بطاقة اليوم: هدوء لا احتفال صاخب.
      notifier.value = at(ramadan12, 17, 45, 1);
      await tester.pump();
      expect(find.text('تقبّل الله صيامك'), findsOneWidget);
      expect(find.text('المتبقّي على فجر غداً'), findsOneWidget);
      expect(find.text('11:24:59'), findsOneWidget);
      expect(identical(tester.widget(find.byType(RamadanMoon)), moon), isTrue,
          reason: 'حتى الحدّ لا يمسّ المشهد');
      final lantern =
          tester.widget<RamadanLantern>(find.byType(RamadanLantern));
      expect(lantern.glow, 1, reason: 'الفانوس مكتمل عند الإفطار');
      expect(tester.takeException(), isNull);
    });

    testWidgets('سحور هادئ قبل الفجر بفانوس خافت', (tester) async {
      await pumpBody(tester, now: at(ramadan12, 4, 0));
      expect(find.text('سحور هادئ'), findsOneWidget);
      expect(find.text('المتبقّي على أذان الفجر'), findsOneWidget);
      expect(find.text('01:10:00'), findsOneWidget);
      final lantern =
          tester.widget<RamadanLantern>(find.byType(RamadanLantern));
      expect(lantern.glow, closeTo(0.18, 0.001));
      expect(tester.takeException(), isNull);
    });

    testWidgets('تجريبي وغائب: رسالة صادقة وصفر أرقام مخترعة', (tester) async {
      await pumpBody(
        tester,
        now: at(ramadan12, 16, 0),
        today: day(ramadan12, source: PrayerTimesSource.demo),
        tomorrow: day(plusDays(ramadan12, 1), source: PrayerTimesSource.demo),
        imsakia: AsyncData(RamadanImsakia(
          days: const [],
          isDemo: true,
          failureLabel: 'الإمساكية تحتاج مواقيت موقعك الحقيقية.',
          startDate: DateTime(2027, 2, 8),
          monthLength: 30,
        )),
      );
      expect(find.textContaining('تجريبية وليست فعلية'), findsOneWidget);
      expect(find.byType(PrayerCountdownText), findsNothing);
      expect(find.text('5:45 م'), findsNothing,
          reason: 'لا مغرب تجريبي في أي مكان');
      expect(
          find.textContaining('تحتاج مواقيت موقعك الحقيقية'), findsOneWidget);

      await pumpBody(tester, now: at(ramadan12, 16, 0), withPrayers: false);
      expect(find.textContaining('غير متاحة الآن'), findsOneWidget);
      expect(find.byType(PrayerCountdownText), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('المحفوظ يعمل وموسوم، لا صامتاً كأنه جلب جديد', (tester) async {
      await pumpBody(
        tester,
        now: at(ramadan12, 16, 20, 24),
        today: day(ramadan12, source: PrayerTimesSource.cache),
      );
      expect(find.text('01:24:36'), findsOneWidget);
      expect(find.text('مواقيت محفوظة لنفس الموقع والإعدادات'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('الختمة والعشر والإمساكية', () {
    testWidgets('تعليم وإلغاء وموضع حالي بلا سلاسل ولا دَين', (tester) async {
      int? toggled;
      int? current;
      var currentSet = false;
      await pumpBody(
        tester,
        now: at(ramadan12, 16, 0),
        khatma: const AsyncData(
          KhatmaState(completedJuz: {1, 2, 3}, currentJuz: 4),
        ),
        onToggleJuz: (juz) => toggled = juz,
        onCurrentJuz: (juz) {
          current = juz;
          currentSet = true;
        },
      );
      expect(find.text('3 من 30'), findsOneWidget);
      expect(find.textContaining('أكمل من حيث وقفت: الجزء 4'), findsOneWidget);
      expect(find.textContaining('لا سلاسل ولا حساب تأخير'), findsOneWidget);
      Finder cell(String n) =>
          find.descendant(of: find.byType(GridView), matching: find.text(n));
      await tester.tap(cell('5'));
      expect(toggled, 5);
      await tester.tap(cell('2'));
      expect(toggled, 2, reason: 'الإلغاء لمسة عادية كالتعليم');
      await tester.longPress(cell('6'));
      expect(currentSet, isTrue);
      expect(current, 6);
      expect(tester.takeException(), isNull);
    });

    testWidgets('فشل تحميل الختمة لا يعرض فارغة ولا يفتح كتابة',
        (tester) async {
      await pumpBody(
        tester,
        now: at(ramadan12, 16, 0),
        khatma: AsyncError(StateError('تلف'), StackTrace.empty),
      );
      expect(find.textContaining('لم تُعرض فارغة'), findsOneWidget);
      expect(find.byType(GridView), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ليلة 21 تبدأ مغرب 20، والعشر من يوم 21', (tester) async {
      await pumpBody(tester, now: at(DateTime(2027, 2, 27), 16, 0));
      expect(find.text('ليلة 21'), findsOneWidget);
      expect(find.text('تبدأ مغرب اليوم'), findsOneWidget,
          reason: 'يوم 20: مغربه يفتح ليلة 21');
      expect(find.text('ليلة 29'), findsOneWidget);
      expect(find.text('من مغرب 28'), findsOneWidget);

      await pumpBody(tester, now: at(DateTime(2027, 2, 28), 16, 0));
      expect(find.textContaining('أنت فيها'), findsOneWidget);
      expect(find.text('تبدأ مغرب اليوم'), findsNothing,
          reason: 'نهار 21 ليس ليلة 21');
      expect(find.text('من مغرب 20'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('إمساكية حقيقية باليوم مميزاً، ونقص معلن، وصفوف كسولة',
        (tester) async {
      await pumpBody(tester, now: at(ramadan12, 16, 0));
      expect(find.text('الإمساكية'), findsOneWidget);
      expect(find.text('12 رمضان · اليوم'), findsOneWidget);
      expect(find.text('1 رمضان'), findsOneWidget);
      expect(find.text('30 رمضان'), findsOneWidget);

      final status = ramadanStatus(ramadan12);
      await pumpBody(
        tester,
        now: at(ramadan12, 16, 0),
        imsakia: AsyncData(RamadanImsakia(
          days: [day(status.startDate)],
          isDemo: false,
          failureLabel: 'المتاح الآن 1 من 30 يوماً بمواقيت حقيقية.',
          startDate: status.startDate,
          monthLength: 30,
        )),
      );
      expect(find.textContaining('المتاح الآن 1 من 30'), findsOneWidget);
      expect(find.text('1 رمضان'), findsOneWidget);
      expect(find.text('2 رمضان'), findsNothing, reason: 'الناقص لا يُملأ');

      // على ارتفاع هاتف فعلي آخر الشهر لم يُبنَ بعد: SliverList كسولة.
      await pumpBody(tester, now: at(ramadan12, 16, 0), height: 800);
      expect(find.text('30 رمضان'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('الفاتح الزجاجي والخط الكبير والمزوّدات', () {
    testWidgets('فاتح بلا بلور حيّ، وخط 1.3 على عرض A52 بلا فيض',
        (tester) async {
      await pumpBody(tester,
          now: at(ramadan12, 16, 20, 24), dark: false, textScale: 1.3);
      expect(find.text('12 رمضان'), findsWidgets);
      expect(find.text('01:24:36'), findsOneWidget);
      expect(find.byType(BackdropFilter), findsNothing);
      expect(find.byType(RamadanMoon), findsOneWidget);
      expect(tester.takeException(), isNull,
          reason: 'لا فيض عند خط كبير على 360');

      await pumpBody(tester,
          now: at(before, 21, 0), dark: false, textScale: 1.3);
      expect(find.text('رمضان يقترب'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('الشاشة الكاملة بمزوّدين مستبدلين: ختمة تُعلَّم فعلاً',
        (tester) async {
      tester.view.physicalSize = const Size(360, 4600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final today = DateTime.now();
      final status = ramadanStatus(today);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ramadanOffsetProvider.overrideWith(_FakeOffsetNotifier.new),
            khatmaProvider.overrideWith(_FakeKhatmaNotifier.new),
            prayerDaysProvider.overrideWith(
              () => _FakePrayerDaysNotifier([
                day(today),
                day(plusDays(today, 1)),
              ]),
            ),
            imsakiaProvider.overrideWith(
              (ref) async => RamadanImsakia(
                days: const [],
                isDemo: false,
                failureLabel: 'إمساكية اختبار فارغة بصدق.',
                startDate: status.startDate,
                monthLength: status.monthLength,
              ),
            ),
          ],
          child: MaterialApp(
            theme: RafiqTheme.dark(),
            builder: (context, child) =>
                Directionality(textDirection: TextDirection.rtl, child: child!),
            home: const RamadanScreen(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('ختمة رمضان'), findsOneWidget);
      expect(find.text('1 من 30'), findsOneWidget);
      expect(find.text('إمساكية اختبار فارغة بصدق.'), findsOneWidget);
      await tester.tap(
        find.descendant(of: find.byType(GridView), matching: find.text('2')),
      );
      await tester.pump();
      expect(find.text('2 من 30'), findsOneWidget,
          reason: 'اللمسة وصلت المزوّد ورجعت واجهة');
      expect(tester.takeException(), isNull);
      // إطفاء مؤقّت الثانية قبل نهاية الاختبار.
      await tester.pumpWidget(const SizedBox());
    });
  });
}

class _FakeOffsetNotifier extends RamadanOffsetNotifier {
  @override
  Future<int> build() async => 0;

  @override
  Future<void> setOffset(int offset) async => state = AsyncData(offset);
}

class _FakeKhatmaNotifier extends KhatmaNotifier {
  @override
  Future<KhatmaState> build() async => const KhatmaState(completedJuz: {1});

  @override
  Future<void> toggleJuz(int juz) async =>
      state = AsyncData(state.value!.toggleJuz(juz));

  @override
  Future<void> setCurrentJuz(int? juz) async =>
      state = AsyncData(state.value!.withCurrentJuz(juz));
}

class _FakePrayerDaysNotifier extends PrayerDaysNotifier {
  _FakePrayerDaysNotifier(this.days);

  final List<DayPrayers> days;

  @override
  Future<PrayerDaysData> build() async =>
      PrayerDaysData(days: days, source: PrayerTimesSource.network);
}
