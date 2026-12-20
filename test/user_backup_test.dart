import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rafiq/core/storage/user_backup.dart';
import 'package:rafiq/features/prayer/prayer_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// نسخة بيانات المستخدم اليدوية: ذهاب وعودة بتاتاً، قائمة بيضاء
/// مغلقة، صفر كتابات عند أي فشل فحص، وجورنال يسترجع كاملاً بعد
/// قتل منتصف استيراد أو فشل كتابة. «صفر كتابات» تُقاس بخريطة
/// الجهاز كلها قبل وبعد، لا بمفتاح واحد.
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

  // إعدادات دمنهور الحقيقية الصيغة: يدوي البحيرة، طريقة مصر،
  // فروق وإشعارات مخصصة، وGPS محفوظ.
  const damanhour = PrayerSettings(
    locationMode: LocationMode.manual,
    governorateId: 'beheira',
    gpsLatitude: 31.0341,
    gpsLongitude: 30.4682,
    gpsLabel: 'موقعي الحالي',
    methodId: 5,
    school: 0,
    tuneMinutes: {PrayerKey.fajr: 2, PrayerKey.maghrib: -1},
    notificationsEnabled: true,
    bypassDoNotDisturb: false,
    perPrayer: {
      PrayerKey.fajr: PrayerNotificationSetting(
        enabled: true,
        sound: AdhanSound.fullAdhan,
        preAlertMinutes: 5,
        iqamaEnabled: true,
        iqamaMinutes: 20,
      ),
      PrayerKey.isha: PrayerNotificationSetting(
        enabled: false,
        sound: AdhanSound.silent,
        preAlertMinutes: 10,
      ),
    },
  );
  final settingsRaw = jsonEncode(damanhour.toJson());

  Map<String, Object> realistic() => {
        'prayer_settings_v1': settingsRaw,
        'prayer_settings_v1_shadow': settingsRaw,
        'quran_last_position_v1': jsonEncode(
            {'surahNumber': 18, 'surahName': 'الكهف', 'ayahNumber': 7}),
        'quran_favorites_v1': jsonEncode([
          {'surahNumber': 2, 'surahName': 'البقرة', 'ayahNumber': 255},
          {'surahNumber': 36, 'surahName': 'يس'},
        ]),
        'quran_font_size_v1': 30.0,
        'azkar_favorites_v1': ['morning_kursi', 'morning_sayyid'],
        'azkar_custom_name_v1': 'قائمة عرفات {ليست JSON}',
        'azkar_custom_ids_v1': ['morning_sayyid', 'morning_kursi'],
        'azkar_progress_v1': jsonEncode({
          'morning': {'index': 3, 'remaining': 2},
          'evening': {'index': 5, 'remaining': 1},
        }),
        'azkar_history_v1': jsonEncode([
          {
            'categoryId': 'morning',
            'categoryTitle': 'أذكار الصباح',
            'completedAt': '2026-12-18T06:30:00.000',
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
      };

  const caches = <String, Object>{
    'quran_surahs_v1': 'كاش-سور',
    'quran_surah_2_uthmani_v1': 'كاش-سورة',
    'prayer_times_cache_v1': 'كاش-مواقيت',
    'notification_sync_state_v1': 'مزامنة',
    'notification_permission_requested_v1': true,
    'dnd_channel_built_with_policy_v2': true,
    'widget_days_v2': 'ويدجت',
  };

  /// مظروف مصطنع ببصمة سليمة، حتى يثبت كل اختبار أن الحارس
  /// المقصود (قائمة بيضاء/نوع/إصدار) هو الرافض لا البصمة.
  String craft(
    Map<String, Object?> entries, {
    int version = 1,
    String app = 'rafiq',
    String createdAtIso = '2026-12-20T19:00:00.000Z',
  }) {
    return jsonEncode({
      'app': app,
      'backupVersion': version,
      'createdAtIso': createdAtIso,
      'checksum': userBackupChecksumForTesting(
        app: app,
        backupVersion: version,
        createdAtIso: createdAtIso,
        entries: entries,
      ),
      'entries': entries,
    });
  }

  group('ذهاب وعودة', () {
    test(
        '[آلي] السبعة عشر مفتاحاً بتاتاً، دمنهور دمنهور، وكاش الجهاز '
        'الجديد لا يُلمس', () async {
      final source = await seed({...realistic(), ...caches});
      final exported =
          exportUserBackup(source, now: DateTime.utc(2026, 12, 20, 19));
      expect(exported.keyCount, 17);
      expect(exported.skipped, isEmpty);
      expect(exported.createdAt, DateTime.utc(2026, 12, 20, 19));

      final inspection = inspectUserBackup(exported.text);
      expect(inspection.ok, isTrue);
      expect(inspection.keyCount, 17);
      expect(inspection.createdAt, DateTime.utc(2026, 12, 20, 19));

      // جهاز آخر: بيانات مختلفة وكاش خاص به.
      final target = await seed({
        'prayer_settings_v1': '{"governorateId":"cairo"}',
        'tasbeeh_sound_v1': false,
        'quran_surahs_v1': 'كاش-الجهاز-الجديد',
      });
      final result = await importUserBackup(target, '  ${exported.text}\n');
      expect(result.ok, isTrue, reason: result.error ?? '');
      expect(result.keyCount, 17);
      expect(result.createdAt, DateTime.utc(2026, 12, 20, 19));
      expect(device(target), {
        ...realistic(),
        'quran_surahs_v1': 'كاش-الجهاز-الجديد',
      });
      expect(target.get('quran_font_size_v1'), isA<double>());
      expect(target.containsKey(userBackupJournalKey), isFalse);

      final restored = PrayerSettings.fromJson(
          jsonDecode(target.getString('prayer_settings_v1')!)
              as Map<String, dynamic>);
      expect(restored.effectiveLocation.label, 'البحيرة – دمنهور');
      expect(restored.toJson(), damanhour.toJson());
    });

    test('[آلي] الغائب يبقى غائباً، وغائب في النسخة لا يمسح حاضراً', () async {
      final source = await seed({
        'prayer_settings_v1': settingsRaw,
        'tasbeeh_sound_v1': true,
      });
      final exported = exportUserBackup(source);
      expect(exported.exportedKeys, ['prayer_settings_v1', 'tasbeeh_sound_v1']);
      expect(exported.text, isNot(contains('tasbeeh_sessions_v1')));

      final sessions = realistic()['tasbeeh_sessions_v1']!;
      final target = await seed({
        'tasbeeh_sessions_v1': sessions,
        'quran_font_size_v1': 22.0,
      });
      final result = await importUserBackup(target, exported.text);
      expect(result.ok, isTrue, reason: result.error ?? '');
      expect(device(target), {
        'tasbeeh_sessions_v1': sessions, // سبحة اليوم لم تمحها نسخة أقدم
        'quran_font_size_v1': 22.0,
        'prayer_settings_v1': settingsRaw,
        'tasbeeh_sound_v1': true,
      });
    });

    test('[آلي] كاش ومزامنة وويدجت وأذونات وجورنال لا تُصدَّر', () async {
      final prefs = await seed({
        ...realistic(),
        ...caches,
        userBackupJournalKey: 'جورنال-قديم',
      });
      final exported = exportUserBackup(prefs);
      expect(exported.keyCount, 17);
      for (final key in [...caches.keys, userBackupJournalKey]) {
        expect(exported.text, isNot(contains(key)), reason: key);
      }
      expect(exported.text, isNot(contains('كاش-سورة')));
    });

    test(
        '[آلي] نوع خاطئ ونص تالف على الجهاز: يُتركان ويُذكران، '
        'والباقي سليم قابل للاستيراد', () async {
      final prefs = await seed({
        ...realistic(),
        'quran_font_size_v1': 30, // صحيح مكان عشري
        'azkar_progress_v1': '{"morning":', // JSON مقطوع
        'tasbeeh_haptics_v1': 'نعم',
        'azkar_favorites_v1': 'morning_kursi',
      });
      final exported = exportUserBackup(prefs);
      expect(exported.keyCount, 13);
      expect(exported.skipped.map((s) => s.key), [
        'quran_font_size_v1',
        'azkar_favorites_v1',
        'azkar_progress_v1',
        'tasbeeh_haptics_v1',
      ]);
      expect(exported.skipped.every((s) => s.reason.isNotEmpty), isTrue);
      expect(inspectUserBackup(exported.text).ok, isTrue,
          reason: 'لا ننتج نسخة ترفضها قواعدنا');
    });

    test('[آلي] جهاز جديد: نسخة فارغة معلنة، واستيرادها مرفوض بصفر كتابات',
        () async {
      final empty = exportUserBackup(await seed({}));
      expect(empty.keyCount, 0);
      final target = await seed({'tasbeeh_sound_v1': true});
      final before = device(target);
      final result = await importUserBackup(target, empty.text);
      expect(result.ok, isFalse);
      expect(result.error, contains('فارغة'));
      expect(device(target), before);
    });

    test('[آلي] 24 صحيحاً في JSON لحجم خط يُطبَّع عشرياً', () async {
      final target = await seed({});
      final result =
          await importUserBackup(target, craft({'quran_font_size_v1': 24}));
      expect(result.ok, isTrue, reason: result.error ?? '');
      expect(target.get('quran_font_size_v1'), 24.0);
      expect(target.get('quran_font_size_v1'), isA<double>());
    });
  });

  group('فحص قبل أي كتابة: كل فشل صفر كتابات', () {
    Future<void> rejected(String text, {String? errorContains}) async {
      final target = await seed({...realistic(), ...caches});
      final before = device(target);
      final result = await importUserBackup(target, text);
      expect(result.ok, isFalse);
      expect(result.error, isNotEmpty);
      if (errorContains != null) {
        expect(result.error, contains(errorContains));
      }
      expect(device(target), before,
          reason: 'صفر كتابات: لا بيانات ولا جورنال');
    }

    test('[آلي] مفتاح غريب وكاش ببصمة سليمة: رفض كامل', () async {
      await rejected(
        craft({'tasbeeh_sound_v1': false, 'evil_key': 'x'}),
        errorContains: 'evil_key',
      );
      await rejected(craft({'quran_surahs_v1': 'كاش منقول'}));
      await rejected(craft({userBackupJournalKey: 'جورنال مزروع'}));
    });

    test('[آلي] بصمة تالفة: حرف واحد تغيّر في البيانات', () async {
      final source = await seed(realistic());
      final text = exportUserBackup(source).text;
      final tampered = text.replaceFirst('beheira', 'beheirx');
      expect(tampered, isNot(text));
      await rejected(tampered, errorContains: 'بصمتها');
    });

    test('[آلي] إصدار أحدث مرفوض برسالة تحديث، وأقدم/غير مفهوم كذلك', () async {
      await rejected(craft({'tasbeeh_sound_v1': true}, version: 2),
          errorContains: 'أحدث');
      await rejected(craft({'tasbeeh_sound_v1': true}, version: 0));
    });

    test('[آلي] JSON مقطوع، ليس رفيق، فارغ، ونص عادي', () async {
      final source = await seed(realistic());
      final text = exportUserBackup(source).text;
      await rejected(text.substring(0, text.length ~/ 2),
          errorContains: 'مقطوعاً');
      await rejected(craft({'tasbeeh_sound_v1': true}, app: 'other'));
      await rejected('   ');
      await rejected('السلام عليكم');
      await rejected('[]');
      await rejected(
          craft({'tasbeeh_sound_v1': true}, createdAtIso: 'ليس تاريخاً'));
    });

    test('[آلي] أنواع خاطئة وJSON داخلي تالف ببصمة سليمة', () async {
      await rejected(craft({'tasbeeh_sound_v1': 'نعم'}));
      await rejected(craft({'quran_font_size_v1': 'كبير'}));
      await rejected(craft({
        'azkar_favorites_v1': ['a', 3]
      }));
      await rejected(craft({'prayer_settings_v1': '{"x":'}));
      await rejected(craft({'prayer_settings_v1': 5}));
      // مفتاح سليم مع تالف: لا نصف استيراد.
      await rejected(craft({
        'tasbeeh_sound_v1': false,
        'azkar_progress_v1': 'ليس JSON',
      }));
    });

    test('[آلي] النصان الحران وحدهما يقبلان غير JSON', () async {
      final target = await seed({});
      final result = await importUserBackup(
        target,
        craft({
          'azkar_custom_name_v1': 'أذكاري {صباحاً',
          'tasbeeh_active_id_v1': 'custom_1',
        }),
      );
      expect(result.ok, isTrue, reason: result.error ?? '');
      expect(target.getString('azkar_custom_name_v1'), 'أذكاري {صباحاً');
    });
  });

  group('الجورنال: قتل وفشل واسترجاع', () {
    test(
        '[محاكاة] قتل منتصف استيراد: استرجاع كامل بما فيه حذف '
        'ما كان غائباً وإرجاع نوع خاطئ كما كان', () async {
      final original = <String, Object>{
        'prayer_settings_v1': settingsRaw,
        'quran_font_size_v1': 30, // نوع خاطئ قائم: يعود كما كان
        'tasbeeh_sound_v1': true,
        'quran_surahs_v1': 'كاش-لا-يُلمس',
      };
      final prefs = await seed(original);
      // استيراد بدأ: الجورنال كُتب، وبعض الكتابات وصلت، ثم قُتل.
      await prefs.setString(
          userBackupJournalKey, importJournalTextForTesting(prefs));
      await prefs.setString('prayer_settings_v1', '{"governorateId":"cairo"}');
      await prefs.setDouble('quran_font_size_v1', 12.0);
      await prefs.setString(
          'tasbeeh_sessions_v1', realistic()['tasbeeh_sessions_v1']! as String);
      await prefs.setStringList('azkar_favorites_v1', ['x']);
      await prefs.remove('tasbeeh_sound_v1');

      final recovery = await recoverPendingImport(prefs);
      expect(recovery.ok, isTrue, reason: recovery.error ?? '');
      expect(recovery.recovered, isTrue);
      expect(device(prefs), original);
      expect(prefs.get('quran_font_size_v1'), isA<int>());

      final again = await recoverPendingImport(prefs);
      expect(again.ok, isTrue);
      expect(again.recovered, isFalse);
      expect(device(prefs), original);
    });

    test(
        '[محاكاة] فشل كتابة أثناء التطبيق: استرجاع فوري كامل '
        'وجورنال محذوف بعده', () async {
      final original = <String, Object>{
        'prayer_settings_v1': settingsRaw,
        'tasbeeh_sound_v1': true,
        'quran_surahs_v1': 'كاش',
      };
      final prefs = await seed(original);
      var failedOnce = false;
      final result = await importUserBackupWithWriteGateForTesting(
        prefs,
        craft({
          'prayer_settings_v1': '{"governorateId":"cairo"}',
          'azkar_favorites_v1': ['morning_kursi'],
          'tasbeeh_sessions_v1': realistic()['tasbeeh_sessions_v1'],
          'tasbeeh_sound_v1': false,
        }),
        (key, perform) async {
          if (key == 'tasbeeh_sessions_v1' && !failedOnce) {
            failedOnce = true;
            return false; // كتابة لم تقبلها المنصة، بعد كتابات نجحت
          }
          return perform();
        },
      );
      expect(failedOnce, isTrue);
      expect(result.ok, isFalse);
      expect(result.error, contains('رجعت بياناتك كاملة'));
      expect(device(prefs), original);
    });

    test('[محاكاة] فشل كتابة الجورنال نفسه: لا كتابة بيانات أصلاً', () async {
      final prefs = await seed({'tasbeeh_sound_v1': true});
      final before = device(prefs);
      final result = await importUserBackupWithWriteGateForTesting(
        prefs,
        craft({'tasbeeh_sound_v1': false}),
        (key, perform) async => key == userBackupJournalKey ? false : await perform(),
      );
      expect(result.ok, isFalse);
      expect(device(prefs), before);
    });

    test('[آلي] جورنال معلّق يُسترجَع قبل استيراد جديد، لا لقطة فوق لقطة',
        () async {
      final prefs = await seed({'tasbeeh_sound_v1': true});
      await prefs.setString(
          userBackupJournalKey, importJournalTextForTesting(prefs));
      await prefs.setString('prayer_settings_v1', '{"نصف":"استيراد"}');

      final result = await importUserBackup(
          prefs, craft({'azkar_custom_name_v1': 'قائمتي'}));
      expect(result.ok, isTrue, reason: result.error ?? '');
      expect(
          device(prefs),
          {
            'tasbeeh_sound_v1': true,
            'azkar_custom_name_v1': 'قائمتي',
          },
          reason: 'نصف الاستيراد القديم استُرجع، ثم الجديد وحده');
    });

    test('[آلي] جورنال تالف: يبقى مكانه، لا استرجاع مدّعى ولا استيراد',
        () async {
      final prefs = await seed({
        'tasbeeh_sound_v1': true,
        userBackupJournalKey: '{"journalVersion":1,"snapshot":{',
      });
      final before = device(prefs);

      final recovery = await recoverPendingImport(prefs);
      expect(recovery.ok, isFalse);
      expect(recovery.recovered, isFalse);
      expect(device(prefs), before);

      final result =
          await importUserBackup(prefs, craft({'tasbeeh_sound_v1': false}));
      expect(result.ok, isFalse);
      expect(device(prefs), before);
    });

    test('[آلي] بلا جورنال: الإقلاع بلا أي كتابة', () async {
      final prefs = await seed({...realistic(), ...caches});
      final before = device(prefs);
      final recovery = await recoverPendingImport(prefs);
      expect(recovery.ok, isTrue);
      expect(recovery.recovered, isFalse);
      expect(device(prefs), before);
    });
  });
}
