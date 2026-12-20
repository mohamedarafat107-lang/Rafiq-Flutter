import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rafiq/core/storage/user_backup.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// شروط عرفات الخمسة لاعتماد «لا SQLite الآن» (2026-12-20)، ما يخص
/// الكود منها هنا باختبار لكل نقطة، لا بنقطة واحدة مختارة:
///
/// 1. النسخة مستقلة: التصدير لا يكتب شيئاً، والنص يعيش بعد مسح
///    بيانات التطبيق كلها ويسترجعها على جهاز فارغ.
/// 2. ذرية كلية: كل حالة وسيطة ممكنة بعد قتل العملية تنتهي عند
///    الإقلاع إما للقديم كاملاً أو للجديد كاملاً — لا خليط أبداً.
/// 3. إغلاق بالقوة أثناء الاسترجاع: قتل محاكى قبل الجورنال، وبعده،
///    وبعد كل مفتاح من الواحد والعشرين، وبعد حذف الجورنال، وقتل أثناء
///    استرجاع الإقلاع نفسه، وفشل كتابة محقون في كل كتابة على حدة.
/// 4. سلامة بعد النسخ والاسترجاع: بتاتاً ودلالياً (أذكار ومفضلة
///    وسجلات وسبحة وإعدادات)، ونسخة ثانية من المسترجَع مطابقة
///    للأولى حرفياً، وحارس مصدر: أي مفتاح تخزين جديد في lib يفشل
///    هنا حتى يُصنَّف (بيانات مستخدم تدخل النسخة، أو كاش/حالة جهاز).
/// 5. محفّزات إعادة تقييم قاعدة البيانات موثقة في
///    DATA-PROTECTION-REPORT.md، لا كود لها عمداً.
///
/// حدود المحاكاة بصراحة: «القتل» هنا بناء حالة القرص التي يتركها
/// قتل فعلي بين كتابتين مكتملتين، ثم تشغيل استرجاع الإقلاع الحقيقي
/// عليها. كتابات SharedPreferences القديمة على أندرويد commit()
/// متزامنة (متحقق من مصدر الإضافة، انظر التقرير)، فلا حالة «نصف
/// مفتاح» بين الكتابات؛ قتل عملية حقيقي على هاتف وانقطاع طاقة
/// لحظة كتابة نظام الملفات يبقيان [غير مختبر] في التقرير.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<SharedPreferences> seed(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(values);
    return SharedPreferences.getInstance();
  }

  Map<String, Object?> device(SharedPreferences prefs) => {
        for (final key in prefs.getKeys())
          key: switch (prefs.get(key)) {
            final List<dynamic> list => List<Object?>.of(list),
            final other => other,
          },
      };

  // حالتان كاملتان مختلفتان في كل مفتاح من الواحد والعشرين
  // (17 قائمة + 4 رمضان)، حتى يظهر
  // أي خليط فوراً. القيم واقعية الصيغة، ومنها حقل done من E14.
  Map<String, Object> stateA() => {
        'prayer_settings_v1': jsonEncode({
          'locationMode': 'manual',
          'governorateId': 'beheira',
          'methodId': 5
        }),
        'prayer_settings_v1_shadow': jsonEncode({
          'locationMode': 'manual',
          'governorateId': 'beheira',
          'methodId': 5
        }),
        'quran_last_position_v1': jsonEncode(
            {'surahNumber': 18, 'surahName': 'الكهف', 'ayahNumber': 7}),
        'quran_favorites_v1': jsonEncode([
          {'surahNumber': 2, 'surahName': 'البقرة', 'ayahNumber': 255},
          {'surahNumber': 36, 'surahName': 'يس'},
        ]),
        'quran_font_size_v1': 30.0,
        'azkar_favorites_v1': ['morning_kursi', 'morning_sayyid'],
        'azkar_custom_name_v1': 'قائمة عرفات',
        'azkar_custom_ids_v1': [
          'morning_sayyid',
          'morning_kursi',
          'evening_kursi'
        ],
        'azkar_progress_v1': jsonEncode({
          'morning': {
            'index': 3,
            'remaining': 2,
            'done': ['morning_kursi', 'morning_ikhlas'],
          },
          'evening': {'index': 5, 'remaining': 1},
        }),
        'azkar_history_v1': jsonEncode([
          {
            'categoryId': 'morning',
            'categoryTitle': 'أذكار الصباح',
            'completedAt': '2026-12-18T06:30:00.000',
          },
          {
            'categoryId': 'sleep',
            'categoryTitle': 'أذكار النوم',
            'completedAt': '2026-12-19T23:10:00.000',
          },
        ]),
        'azkar_font_size_v1': 27.5,
        'azkar_reminders_v1': jsonEncode({
          'morningEnabled': true,
          'morningHour': 5,
          'morningMinute': 30,
          'eveningEnabled': true,
          'eveningHour': 16,
          'eveningMinute': 45,
        }),
        'tasbeeh_sessions_v1': jsonEncode([
          {
            'id': 'subhanallah',
            'dhikrText': 'سبحان الله',
            'count': 13,
            'goal': 33,
            'totalCount': 500,
            'completedRounds': 15,
          },
        ]),
        'tasbeeh_active_id_v1': 'subhanallah',
        'tasbeeh_daily_log_v1':
            jsonEncode({'2026-12-19': 120, '2026-12-20': 40}),
        'tasbeeh_haptics_v1': false,
        'tasbeeh_sound_v1': true,
        // رمضان: ضبط رؤية وخانتا ختمة ومؤشرها (21 مفتاحاً الآن).
        'ramadan_sighting_offset_v1': -1,
        'ramadan_khatma_record.slot_a': jsonEncode({
          'schemaVersion': 1,
          'generation': 2,
          'data': {
            'completedJuz': [1, 2, 3],
            'currentJuz': 4
          },
        }),
        'ramadan_khatma_record.slot_b': jsonEncode({
          'schemaVersion': 1,
          'generation': 1,
          'data': {
            'completedJuz': [1, 2],
            'currentJuz': 3
          },
        }),
        'ramadan_khatma_record.pointer': 'a',
      };

  Map<String, Object> stateB() => {
        'prayer_settings_v1':
            jsonEncode({'locationMode': 'manual', 'governorateId': 'cairo'}),
        'prayer_settings_v1_shadow':
            jsonEncode({'locationMode': 'manual', 'governorateId': 'cairo'}),
        'quran_last_position_v1':
            jsonEncode({'surahNumber': 1, 'surahName': 'الفاتحة'}),
        'quran_favorites_v1': jsonEncode(<Object>[]),
        'quran_font_size_v1': 24.0,
        'azkar_favorites_v1': ['sleep_ayat'],
        'azkar_custom_name_v1': 'قائمة أخرى',
        'azkar_custom_ids_v1': ['sleep_ayat'],
        'azkar_progress_v1': jsonEncode({
          'sleep': {'index': 1, 'remaining': 3}
        }),
        'azkar_history_v1': jsonEncode(<Object>[]),
        'azkar_font_size_v1': 20.0,
        'azkar_reminders_v1': jsonEncode({'morningEnabled': false}),
        'tasbeeh_sessions_v1': jsonEncode([
          {'id': 'alhamdulillah', 'count': 0, 'goal': 100}
        ]),
        'tasbeeh_active_id_v1': 'alhamdulillah',
        'tasbeeh_daily_log_v1': jsonEncode({'2026-12-20': 1}),
        'tasbeeh_haptics_v1': true,
        'tasbeeh_sound_v1': false,
        'ramadan_sighting_offset_v1': 1,
        'ramadan_khatma_record.slot_a': jsonEncode({
          'schemaVersion': 1,
          'generation': 1,
          'data': {'completedJuz': <int>[], 'currentJuz': null},
        }),
        'ramadan_khatma_record.slot_b': jsonEncode({
          'schemaVersion': 1,
          'generation': 2,
          'data': {
            'completedJuz': [30],
            'currentJuz': 30
          },
        }),
        'ramadan_khatma_record.pointer': 'b',
      };

  const deviceOnly = <String, Object>{
    'quran_surahs_v1': 'كاش',
    'widget_days_v2': 'ويدجت',
  };

  Future<void> writeValue(
      SharedPreferences prefs, String key, Object value) async {
    switch (value) {
      case String():
        await prefs.setString(key, value);
      case double():
        await prefs.setDouble(key, value);
      case int():
        await prefs.setInt(key, value);
      case bool():
        await prefs.setBool(key, value);
      case List<String>():
        await prefs.setStringList(key, value);
      default:
        fail('نوع غير متوقع في حالة الاختبار: $key');
    }
  }

  test('[آلي] الحالتان مختلفتان في كل مفتاح، وإلا فاختبارات القتل بلا معنى',
      () {
    expect(stateA().keys.toSet(), userBackupKeys.toSet());
    expect(stateB().keys.toSet(), userBackupKeys.toSet());
    for (final key in userBackupKeys) {
      expect(stateA()[key], isNot(stateB()[key]), reason: key);
    }
  });

  group('الشرط 1: النسخة مستقلة عن بيانات التطبيق', () {
    test(
        '[آلي] التصدير صفر كتابات، والنص يسترجع كاملاً بعد مسح '
        'بيانات التطبيق كلها', () async {
      final prefs = await seed({...stateA(), ...deviceOnly});
      final before = device(prefs);
      final exported =
          exportUserBackup(prefs, now: DateTime.utc(2026, 12, 20, 19));
      expect(device(prefs), before, reason: 'التصدير قراءة فقط');
      expect(exported.keyCount, 21);

      // مسح بيانات التطبيق / هاتف جديد: لا شيء من الأصل باقٍ.
      final wiped = await seed({});
      expect(device(wiped), isEmpty);
      expect(inspectUserBackup(exported.text).ok, isTrue,
          reason: 'النص مكتفٍ بذاته، لا يرجع لشيء على الجهاز');
      final result = await importUserBackup(wiped, exported.text);
      expect(result.ok, isTrue, reason: result.error ?? '');
      expect(device(wiped), stateA(),
          reason: 'بيانات المستخدم كاملة، والكاش لا يُنقل عمداً');
    });

    test('[آلي] تغيير الأصل بعد التصدير لا يغيّر النسخة المأخوذة', () async {
      final prefs = await seed(stateA());
      final text = exportUserBackup(prefs).text;
      for (final entry in stateB().entries) {
        await writeValue(prefs, entry.key, entry.value);
      }
      final result = await importUserBackup(prefs, text);
      expect(result.ok, isTrue, reason: result.error ?? '');
      expect(device(prefs), stateA());
    });
  });

  group('الشرطان 2 و3: قتل عند كل نقطة، والنهاية كلي أو لا شيء', () {
    test(
        '[محاكاة] قتل قبل الجورنال وبعده وبعد كل مفتاح من 21 '
        'وقبل حذف الجورنال: الإقلاع يرجع بالقديم كاملاً دائماً', () async {
      // k = عدد مفاتيح النسخة الجديدة التي وصلت القرص قبل القتل.
      // k=21 هي أخطر نقطة: كل الجديد كُتب والجورنال لم يُحذف بعد،
      // والقاعدة الصادقة أن الاستيراد لم يكتمل فيرجع القديم كاملاً.
      for (var k = 0; k <= userBackupKeys.length; k++) {
        final prefs = await seed({...stateA(), ...deviceOnly});
        await prefs.setString(
            userBackupJournalKey, importJournalTextForTesting(prefs));
        for (final key in userBackupKeys.take(k)) {
          await writeValue(prefs, key, stateB()[key]!);
        }
        // هنا قُتلت العملية. الإقلاع التالي:
        final recovery = await recoverPendingImport(prefs);
        expect(recovery.ok, isTrue, reason: 'k=$k ${recovery.error}');
        expect(recovery.recovered, isTrue, reason: 'k=$k');
        expect(device(prefs), {...stateA(), ...deviceOnly},
            reason: 'k=$k: القديم كاملاً، لا خليط ولا جورنال باقٍ');
      }
    });

    test('[محاكاة] قتل قبل أي كتابة وبعد حذف الجورنال: لا تغيير في الحالتين',
        () async {
      final before = await seed({...stateA(), ...deviceOnly});
      final r1 = await recoverPendingImport(before);
      expect(r1.recovered, isFalse);
      expect(device(before), {...stateA(), ...deviceOnly});

      // استيراد اكتمل وحُذف جورناله ثم قُتل التطبيق فوراً.
      final after = await seed({...stateB(), ...deviceOnly});
      final r2 = await recoverPendingImport(after);
      expect(r2.recovered, isFalse);
      expect(device(after), {...stateB(), ...deviceOnly},
          reason: 'الجديد كاملاً يبقى، لا رجوع بعد اكتمال');
    });

    test(
        '[محاكاة] قتل أثناء استرجاع الإقلاع نفسه عند كل نقطة: '
        'الإقلاع التالي يكمل الرجوع كاملاً', () async {
      for (var k = 0; k <= userBackupKeys.length; k++) {
        final prefs = await seed({...stateA(), ...deviceOnly});
        final journal = importJournalTextForTesting(prefs);
        // استيراد نصف منفذ، ثم إقلاع استرجع k مفاتيح وقُتل.
        for (final entry in stateB().entries) {
          await writeValue(prefs, entry.key, entry.value);
        }
        await prefs.setString(userBackupJournalKey, journal);
        for (final key in userBackupKeys.take(k)) {
          await writeValue(prefs, key, stateA()[key]!);
        }
        final recovery = await recoverPendingImport(prefs);
        expect(recovery.ok, isTrue, reason: 'k=$k ${recovery.error}');
        expect(device(prefs), {...stateA(), ...deviceOnly},
            reason: 'k=$k: الاسترجاع قابل للإعادة بلا أثر جانبي');
      }
    });

    test(
        '[محاكاة] فشل كتابة محقون في كل كتابة على حدة (جورنال + 21 + '
        'حذف الجورنال): النتيجة القديم كاملاً دائماً', () async {
      final source = await seed(stateB());
      final text = exportUserBackup(source).text;
      // عدّ الكتابات في استيراد ناجح أولاً، فلا رقم مخمّن.
      var writes = 0;
      final counter = await seed({...stateA(), ...deviceOnly});
      final ok = await importUserBackupWithWriteGateForTesting(
        counter,
        text,
        (key, perform) async {
          writes++;
          return perform();
        },
      );
      expect(ok.ok, isTrue, reason: ok.error ?? '');
      expect(writes, 1 + userBackupKeys.length + 1);

      for (var failAt = 1; failAt <= writes; failAt++) {
        final prefs = await seed({...stateA(), ...deviceOnly});
        var n = 0;
        final result = await importUserBackupWithWriteGateForTesting(
          prefs,
          text,
          (key, perform) async {
            n++;
            if (n == failAt) return false;
            return perform();
          },
        );
        expect(result.ok, isFalse, reason: 'failAt=$failAt');
        expect(device(prefs), {...stateA(), ...deviceOnly},
            reason: 'failAt=$failAt: لا نصف استيراد ولا جورنال معلّق');
      }
    });

    test(
        '[محاكاة] فشل أثناء التطبيق وفشل آخر أثناء الرجوع الفوري: '
        'الجورنال يبقى والإقلاع التالي يرجع كاملاً', () async {
      final source = await seed(stateB());
      final text = exportUserBackup(source).text;
      final prefs = await seed({...stateA(), ...deviceOnly});
      var sessionsWrites = 0;
      final result = await importUserBackupWithWriteGateForTesting(
        prefs,
        text,
        (key, perform) async {
          if (key == 'tasbeeh_sessions_v1') {
            sessionsWrites++;
            return false; // يفشل في التطبيق وفي الرجوع معاً
          }
          return perform();
        },
      );
      expect(sessionsWrites, greaterThanOrEqualTo(2));
      expect(result.ok, isFalse);
      expect(prefs.containsKey(userBackupJournalKey), isTrue,
          reason: 'لقطة الأمان لا تُحذف قبل رجوع ناجح');

      final recovery = await recoverPendingImport(prefs);
      expect(recovery.ok, isTrue, reason: recovery.error ?? '');
      expect(device(prefs), {...stateA(), ...deviceOnly});
    });
  });

  group('الشرط 4: سلامة شاملة بعد النسخ والاسترجاع', () {
    test(
        '[آلي] دلالياً: أذكار ومفضلة وسجلات وسبحة وإعدادات، ونسخة '
        'ثانية مطابقة للأولى حرفياً', () async {
      final now = DateTime.utc(2026, 12, 20, 19);
      final source = await seed({...stateA(), ...deviceOnly});
      final first = exportUserBackup(source, now: now);
      expect(first.skipped, isEmpty);

      final target = await seed({...stateB(), 'quran_surahs_v1': 'كاش جديد'});
      final result = await importUserBackup(target, first.text);
      expect(result.ok, isTrue, reason: result.error ?? '');

      final progress = jsonDecode(target.getString('azkar_progress_v1')!)
          as Map<String, dynamic>;
      expect((progress['morning'] as Map)['done'],
          ['morning_kursi', 'morning_ikhlas'],
          reason: 'إكمال E14 الفعلي لا يضيع في النسخ');
      expect(target.getStringList('azkar_favorites_v1'),
          ['morning_kursi', 'morning_sayyid'],
          reason: 'ترتيب المفضلة محفوظ');
      expect(target.getStringList('azkar_custom_ids_v1'),
          ['morning_sayyid', 'morning_kursi', 'evening_kursi']);
      final history = jsonDecode(target.getString('azkar_history_v1')!) as List;
      expect(history.length, 2);
      expect((history.last as Map)['categoryId'], 'sleep');
      final sessions =
          jsonDecode(target.getString('tasbeeh_sessions_v1')!) as List;
      expect((sessions.single as Map)['count'], 13);
      expect((sessions.single as Map)['goal'], 33);
      expect((sessions.single as Map)['totalCount'], 500);
      final log = jsonDecode(target.getString('tasbeeh_daily_log_v1')!)
          as Map<String, dynamic>;
      expect(log, {'2026-12-19': 120, '2026-12-20': 40});
      final quranFav =
          jsonDecode(target.getString('quran_favorites_v1')!) as List;
      expect((quranFav.first as Map)['ayahNumber'], 255);
      final settings = jsonDecode(target.getString('prayer_settings_v1')!)
          as Map<String, dynamic>;
      expect(settings['governorateId'], 'beheira');
      expect(target.get('azkar_font_size_v1'), isA<double>());
      expect(target.getString('quran_surahs_v1'), 'كاش جديد',
          reason: 'كاش الجهاز المستقبِل لا يُلمس');

      final second = exportUserBackup(target, now: now);
      expect(second.text, first.text,
          reason: 'ذهاب وعودة بلا فقد حرف واحد، بصمة وتاريخاً');
    });

    test(
        '[آلي] حارس مصدر: كل مفتاح تخزين في lib مصنَّف، فلا سجل '
        'جديد (ختمة مثلاً) يشحن خارج النسخة صامتاً', () {
      // ليست بيانات مستخدم: كاش يُجلب، حالة جهاز تُزامن، قنوات
      // إشعارات، وجورنال الاستيراد المؤقت. أي مفتاح جديد لا في
      // القائمة البيضاء ولا هنا يفشل الاختبار حتى يقرر صاحبه.
      const notUserData = {
        'quran_surahs_v1', // كاش فهرس
        'prayer_month_v1_', // بادئة كاش مواقيت
        'notification_sync_state_v1',
        'notification_permission_requested_v1',
        'dnd_channel_built_with_policy_v2',
        'widget_days_v2',
        'user_backup_import_journal_v1',
        'rafiq_adhan_v1', // قنوات إشعارات لا مفاتيح تخزين
        'rafiq_adhan_dnd_v1',
        'rafiq_adhan_dnd_v2',
        'rafiq_alert_v1',
        'rafiq_reminders_v1',
        'rafiq_silent_v1',
      };
      final keyPattern = RegExp(r"'([a-z][a-z0-9_]*_v[0-9]+(?:_shadow|_)?)'");
      final found = <String>{};
      for (final file in Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))) {
        for (final match in keyPattern.allMatches(file.readAsStringSync())) {
          found.add(match.group(1)!);
        }
      }
      expect(found, isNotEmpty);
      final unclassified =
          found.difference(userBackupKeys.toSet()).difference(notUserData);
      expect(unclassified, isEmpty,
          reason: 'مفاتيح غير مصنفة: أضفها للنسخة باختبارها أو '
              'وثّق أنها ليست بيانات مستخدم');
      // المفاتيح الديناميكية المعروفة كلها كاش: quran_surah_N و
      // prayer_month. خانات المخزن المحمي (.slot_a/.slot_b/.pointer)
      // تتبع مفتاح سجلها، فيكفي أن مفتاح السجل نفسه يفشل هنا أولاً.
    });
  });
}
