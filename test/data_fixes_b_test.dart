import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rafiq/core/audio/bead_sound.dart';
import 'package:rafiq/core/utils/day_rollover.dart';
import 'package:rafiq/features/azkar/azkar_models.dart';
import 'package:rafiq/features/azkar/azkar_session_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// بناء ب — E12 (منتصف ليل الواجهات) + E14 (إكمال فعلي لا تخطٍّ)
/// + صوت حبة السبحة. قرار عرفات في E14 مختبر حرفياً: تقدم قديم
/// بلا معلومات تخطٍّ ما قبل موضعه مكتمل، ومن الإصلاح الإكمال
/// الفعلي وحده، وقسم بمتخطيات لا يُسجل مكتملاً أبداً.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('E12 عبور منتصف الليل', () {
    final friday = DateTime(2026, 12, 18);
    final saturday = DateTime(2026, 12, 19);

    test('مختار كان اليوم ينتقل لليوم الجديد', () {
      expect(
        selectedDateAfterRollover(
          selected: friday,
          previousToday: friday,
          currentToday: saturday,
        ),
        saturday,
      );
    });

    test('متصفح ليوم آخر عمداً يبقى مكانه، ماضياً كان أو قادماً', () {
      for (final browsed in [DateTime(2026, 12, 10), DateTime(2026, 12, 25)]) {
        expect(
          selectedDateAfterRollover(
            selected: browsed,
            previousToday: friday,
            currentToday: saturday,
          ),
          browsed,
        );
      }
      // من تصفح «غداً» قبل العبور صار مختاره اليوم بعده، بلا حركة.
      expect(
        selectedDateAfterRollover(
          selected: saturday,
          previousToday: friday,
          currentToday: saturday,
        ),
        saturday,
      );
    });

    test('لا تغيّر يوم = لا حركة، وقفزة ساعة بأيام أو للخلف بنفس القاعدة', () {
      expect(
        selectedDateAfterRollover(
          selected: DateTime(2026, 12, 10),
          previousToday: friday,
          currentToday: DateTime(2026, 12, 18, 23, 59),
        ),
        DateTime(2026, 12, 10),
      );
      expect(
        selectedDateAfterRollover(
          selected: friday,
          previousToday: friday,
          currentToday: DateTime(2026, 12, 22),
        ),
        DateTime(2026, 12, 22),
      );
      expect(
        selectedDateAfterRollover(
          selected: saturday,
          previousToday: saturday,
          currentToday: friday,
        ),
        friday,
      );
    });

    test('عبور سنة وشهر التقويم يتبع فقط إن كان شهر المختار', () {
      final old = DateTime(2026, 12, 31);
      final next = selectedDateAfterRollover(
        selected: old,
        previousToday: old,
        currentToday: DateTime(2027),
      );
      expect(next, DateTime(2027));
      expect(
        visibleMonthFollowsRollover(
          visibleMonth: DateTime(2026, 12),
          oldSelected: old,
          newSelected: next,
        ),
        isTrue,
      );
      expect(
        visibleMonthFollowsRollover(
          visibleMonth: DateTime(2026, 10),
          oldSelected: old,
          newSelected: next,
        ),
        isFalse,
        reason: 'متصفح شهر آخر عمداً لا يُخطف',
      );
    });
  });

  group('E14 إكمال فعلي لا موضع', () {
    const items = [
      DhikrItem(id: 'a', text: 'أ', repeat: 3, source: 'م'),
      DhikrItem(id: 'b', text: 'ب', repeat: 2, source: 'م'),
      DhikrItem(id: 'c', text: 'ج', repeat: 1, source: 'م'),
    ];

    test('تخطٍّ لا يُحتسب في النسبة ولا يُنهي إكمالاً', () {
      final s = AzkarSession(items);
      s.next(); // تخطى أ كله
      expect(s.progress, 0);
      expect(s.skippedBeforeCurrent, 1);
      s.tap();
      s.tap(); // أكمل ب، انتقل لج
      expect(s.index, 2);
      expect(s.tap(), TapResult.endedIncomplete);
      expect(s.finished, isFalse);
      expect(s.isFullyComplete, isFalse);
      expect(s.completedItems, 2);
      expect(s.progress, 0.5, reason: '3 تكرارات فعلية من 6، لا 100٪');
    });

    test('عدّ جزئي قبل التخطي يبقى، وإكمال المتبقي يُنهي فعلاً', () {
      final s = AzkarSession(items);
      s.tap(); // 1 من 3
      s.next();
      s.tap();
      s.tap();
      expect(s.tap(), TapResult.endedIncomplete);
      expect(s.goToFirstIncomplete(), isTrue);
      expect(s.index, 0);
      expect(s.remaining, 2, reason: 'عدّه الجزئي لم يُصفَّر');
      s.tap();
      expect(s.tap(), TapResult.finished);
      expect(s.progress, 1);
    });

    test('إكمال كامل بلا تخطٍّ يُنهي، والرجوع بعدّه لا مصفّراً', () {
      final s = AzkarSession(items);
      for (var i = 0; i < 5; i++) {
        s.tap();
      }
      expect(s.tap(), TapResult.finished);
      final back = AzkarSession(items);
      back.tap();
      back.tap();
      back.tap(); // أكمل أ
      back.previous();
      expect(back.remaining, 0, reason: 'مكتمل كما فعله');
      expect(back.tap(), TapResult.advanced, reason: 'نقرة عليه تقدّم لا تعدّ');
      expect(back.index, 1);
    });

    test('قرار عرفات: قديم بلا تخطٍّ ما قبل موضعه مكتمل وتاريخه محفوظ', () {
      final legacy = AzkarProgress.tryFromJson({'index': 2, 'remaining': 1})!;
      expect(legacy.done, isNull);
      expect(legacy.toJson(), {'index': 2, 'remaining': 1},
          reason: 'القديم يمر كما هو بتاتاً إن لم تُلمس جلسته');
      final s = AzkarSession(items, resume: legacy);
      expect(s.completedItems, 2);
      expect(s.tap(), TapResult.finished);
      // قديم في المنتصف: الحالي بمتبقّيه لا مكتملاً ولا مصفّراً.
      final mid = AzkarSession(
        items,
        resume: const AzkarProgress(index: 1, remaining: 1),
      );
      expect(mid.completedItems, 1);
      expect(mid.remaining, 1);
      expect(mid.progress, closeTo(4 / 6, 1e-9));
    });

    test('تقدم جديد يذهب ويعود بمعرّفاته، وإعادة الترتيب لا تنسب عدّاً', () {
      final s = AzkarSession(items);
      s.tap();
      s.next();
      s.tap();
      s.tap();
      final saved = AzkarProgress.tryFromJson(
        jsonDecode(jsonEncode(s.snapshot.toJson())),
      )!;
      final resumed = AzkarSession(items, resume: saved);
      expect(resumed.progress, s.progress);
      expect(resumed.completedItems, 1);
      // قائمة معاد ترتيبها: ب مكتمل أينما صار، وأ جزئي كما هو.
      final reordered =
          AzkarSession([items[2], items[1], items[0]], resume: saved);
      reordered.goToFirstIncomplete();
      expect(reordered.current.id, 'c');
      expect(reordered.completedItems, 1);
    });

    test('done تالفة: نوع خاطئ كقديم، وعنصر تالف وحده، وقصّ على التكرار', () {
      expect(
        AzkarProgress.tryFromJson({'index': 1, 'remaining': 1, 'done': 'x'})!
            .done,
        isNull,
      );
      final s = AzkarSession(
        items,
        resume: AzkarProgress.tryFromJson({
          'index': 0,
          'remaining': 1,
          'done': {'a': 99, 'b': 'تالف', 'c': -2, 'مجهول': 5},
        }),
      );
      expect(s.completedItems, 1, reason: 'أ مقصوص على 3، والباقي لا شيء');
      expect(s.progress, 0.5);
    });

    test('إعادة من الأول لا تنقل إكمالاً، وفارغها ليس قديماً', () {
      final s = AzkarSession(items);
      s.tap();
      s.tap();
      s.tap();
      s.restart();
      expect(s.progress, 0);
      expect(s.snapshot.done, isEmpty);
      final resumed = AzkarSession(items, resume: s.snapshot);
      expect(resumed.progress, 0, reason: 'خريطة فارغة لا تُقرأ ما قبل موضع');
    });
  });

  group('صوت حبة السبحة', () {
    test('القناة تستدعي الحبة والهدف، وغياب الجانب الأصلي صمت آمن', () async {
      final calls = <String>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(BeadSound.channel, (call) async {
        calls.add(call.method);
        return true;
      });
      await BeadSound.playBead();
      await BeadSound.playGoal();
      expect(calls, ['playBead', 'playGoal']);
      messenger.setMockMethodCallHandler(BeadSound.channel, null);
      await BeadSound.playBead(); // MissingPlugin لا يرمي ولا يعطّل عدّاً
    });

    test('الملفات أصلية خفيفة، والكود يحرس الصامت ولا يلمس الأذان', () {
      final bead = File('android/app/src/main/res/raw/tasbeeh_bead.wav');
      final goal = File('android/app/src/main/res/raw/tasbeeh_goal.wav');
      expect(bead.existsSync() && goal.existsSync(), isTrue);
      expect(bead.lengthSync() + goal.lengthSync(), lessThan(23 * 1024));
      expect(bead.readAsBytesSync().sublist(0, 4), 'RIFF'.codeUnits);
      final kotlin = File(
        'android/app/src/main/kotlin/com/arafat/rafiq/MainActivity.kt',
      ).readAsStringSync();
      expect(kotlin, contains('RINGER_MODE_NORMAL'));
      expect(kotlin, contains('R.raw.tasbeeh_bead'));
      expect(kotlin, isNot(contains('adhan')));
      final screen =
          File('lib/features/tasbeeh/tasbeeh_screen.dart').readAsStringSync();
      expect(screen, contains('if (state.soundEnabled)'));
      expect(screen, isNot(contains('SystemSound.play')));
      // لا مكتبة جديدة في هذا البناء.
      final pubspec = File('pubspec.yaml').readAsStringSync();
      for (final pkg in ['audioplayers', 'just_audio', 'soundpool']) {
        expect(pubspec, isNot(contains(pkg)));
      }
    });
  });

  group('E14 على الشاشة', () {
    const items = [
      DhikrItem(id: 'a', text: 'ذكر أول', repeat: 1, source: 'مصدر'),
      DhikrItem(id: 'b', text: 'ذكر ثانٍ', repeat: 1, source: 'مصدر'),
    ];

    Future<SharedPreferences> pumpSession(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(const ProviderScope(
        child: MaterialApp(
          home: AzkarSessionScreen(
            sessionId: 'morning',
            title: 'أذكار الصباح',
            items: items,
          ),
        ),
      ));
      await tester.pump();
      await tester.pump();
      return prefs;
    }

    testWidgets('[محاكاة] تخطٍّ ثم نهاية: لا سجل إكمال، وتقدم محفوظ',
        (tester) async {
      final prefs = await pumpSession(tester);
      await tester.tap(find.text('التالي'));
      await tester.pump();
      expect(find.textContaining('أذكار لم تكتمل بعد: 1'), findsOneWidget);
      await tester.tap(find.text('1')); // عدّاد الذكر الأخير
      await tester.pumpAndSettle();
      expect(find.textContaining('أكملت 1 من 2'), findsOneWidget);
      expect(find.textContaining('لم يُسجَّل القسم مكتملاً'), findsOneWidget);
      expect(prefs.getString('azkar_history_v1'), isNull,
          reason: 'لا إكمال كاذب في السجل');
      expect(prefs.getString('azkar_progress_v1'), contains('"b":1'),
          reason: 'تقدمه الفعلي محفوظ');

      // إكمال المتبقي من الحوار نفسه يُنهي ويُسجل فعلاً.
      await tester.tap(find.text('إكمال المتبقي'));
      await tester.pumpAndSettle();
      expect(find.text('ذكر أول'), findsOneWidget);
      await tester.tap(find.text('1'));
      await tester.pumpAndSettle();
      expect(find.textContaining('وسُجّل في سجل الإكمال'), findsOneWidget);
      expect(prefs.getString('azkar_history_v1'), contains('morning'));
    });
  });
}
