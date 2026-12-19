import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rafiq/features/azkar/azkar_models.dart';
import 'package:rafiq/features/azkar/azkar_providers.dart';
import 'package:rafiq/features/azkar/azkar_session_screen.dart';
import 'package:rafiq/features/azkar/custom_list_screen.dart';
import 'package:rafiq/features/prayer/prayer_models.dart';
import 'package:rafiq/features/prayer/prayer_providers.dart';
import 'package:rafiq/features/quran/quran_providers.dart';
import 'package:rafiq/features/tasbeeh/tasbeeh_models.dart';
import 'package:rafiq/features/tasbeeh/tasbeeh_providers.dart';
import 'package:rafiq/features/tasbeeh/tasbeeh_screen.dart';
import 'package:rafiq/shared/models/quran_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// بناء أ — E6 (بوابة تحميل) + E11 (قراءة متسامحة ونطاقات وظل).
///
/// شروط القبول كما أقرّها عرفات، وكلها هنا اختبارات لا وعود:
/// لا كتابة قبل تحميل ناجح وفشل التحميل لا يفتح البوابة، لا استبدال
/// سليم بتالف أو افتراضي، دمنهور/طريقة مصر/المفضلة/التقدم/السبحة
/// بلا تغيير بتاتاً، لا تغيير مفاتيح ولا حذف ولا ترحيل مدمر.
/// **فشل أي اختبار في هذا الملف يمنع الانتقال والبناء.**
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<SharedPreferences> seed(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(values);
    return SharedPreferences.getInstance();
  }

  Future<SharedPreferences> failingLoader() async =>
      throw StateError('قراءة فاشلة مصطنعة');

  // بيانات سليمة مميزة: البحيرة – دمنهور، طريقة مصر، فروق وإشعارات
  // مخصصة، وGPS صالح محفوظ مع الوضع اليدوي.
  const soundSettings = PrayerSettings(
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
      PrayerKey.sunrise: PrayerNotificationSetting(
        enabled: true,
        sound: AdhanSound.shortAlert,
      ),
      PrayerKey.isha: PrayerNotificationSetting(
        enabled: false,
        sound: AdhanSound.silent,
        preAlertMinutes: 10,
      ),
    },
  );

  group('E6 بوابة التحميل: كتابة قبل تحميل مؤخر مصطنع', () {
    test('[آلي] مفضلة قرآن: لا كتابة قبل التحميل، ثم المحفوظ والفعل معاً',
        () async {
      const saved = [
        QuranFavorite(surahNumber: 2, surahName: 'البقرة', ayahNumber: 255),
        QuranFavorite(surahNumber: 36, surahName: 'يس'),
      ];
      final raw = jsonEncode([for (final f in saved) f.toJson()]);
      final prefs = await seed({'quran_favorites_v1': raw});
      final gate = Completer<SharedPreferences>();
      final notifier = FavoritesNotifier(prefsLoader: () => gate.future);

      final action = notifier
          .toggle(const QuranFavorite(surahNumber: 18, surahName: 'الكهف'));
      await Future<void>.delayed(Duration.zero);
      expect(prefs.getString('quran_favorites_v1'), raw,
          reason: 'لا كتابة قبل اكتمال التحميل');

      gate.complete(prefs);
      await action;
      expect(notifier.state.map((f) => f.key), ['2:255', '36:0', '18:0']);
      expect(jsonDecode(prefs.getString('quran_favorites_v1')!), hasLength(3));
    });

    test('[آلي] إزالة محفوظة قبل التحميل تُحسب بعده لا من الفراغ', () async {
      const saved = [
        QuranFavorite(surahNumber: 2, surahName: 'البقرة'),
        QuranFavorite(surahNumber: 36, surahName: 'يس'),
      ];
      final prefs = await seed({
        'quran_favorites_v1': jsonEncode([for (final f in saved) f.toJson()]),
      });
      final gate = Completer<SharedPreferences>();
      final notifier = FavoritesNotifier(prefsLoader: () => gate.future);
      // لو حُسبت من الحالة الفارغة لأضافت البقرة بدل إزالتها.
      final action = notifier.toggle(saved.first);
      gate.complete(prefs);
      await action;
      expect(notifier.state.map((f) => f.surahNumber), [36]);
    });

    test('[آلي] تحميل متأخر لا يدهس موضعاً وخطاً اختارهما المستخدم', () async {
      final prefs = await seed({
        'quran_last_position_v1': jsonEncode(const ReadingPosition(
                surahNumber: 2, surahName: 'البقرة', ayahNumber: 10)
            .toJson()),
        'quran_font_size_v1': 26.0,
        'azkar_font_size_v1': 24.0,
      });
      final gate = Completer<SharedPreferences>();
      final position = LastPositionNotifier(prefsLoader: () => gate.future);
      final quranFont = QuranFontSizeNotifier(prefsLoader: () => gate.future);
      final azkarFont = AzkarFontSizeNotifier(prefsLoader: () => gate.future);
      final actions = [
        position.save(const ReadingPosition(
            surahNumber: 18, surahName: 'الكهف', ayahNumber: 7)),
        quranFont.set(32),
        azkarFont.set(30),
      ];
      gate.complete(prefs);
      await Future.wait(actions);
      expect(position.state?.surahNumber, 18);
      expect(position.state?.ayahNumber, 7);
      expect(quranFont.state, 32);
      expect(azkarFont.state, 30);
      expect(prefs.getDouble('quran_font_size_v1'), 32);
    });

    test('[آلي] تكبير خط قبل التحميل من الحجم المحفوظ لا الافتراضي', () async {
      final prefs = await seed({'quran_font_size_v1': 36.0});
      final gate = Completer<SharedPreferences>();
      final notifier = QuranFontSizeNotifier(prefsLoader: () => gate.future);
      final action = notifier.adjustBy(2);
      gate.complete(prefs);
      await action;
      expect(notifier.state, 38, reason: '36+2 لا 26+2');
    });

    test('[آلي] تقدم أذكار: قسم يُحدَّث قبل التحميل وباقي الأقسام كما هي',
        () async {
      final prefs = await seed({
        'azkar_progress_v1': jsonEncode({
          'morning': {'index': 3, 'remaining': 2},
          'evening': {'index': 5, 'remaining': 1},
        }),
      });
      final gate = Completer<SharedPreferences>();
      final notifier = AzkarProgressNotifier(prefsLoader: () => gate.future);
      final action =
          notifier.save('morning', const AzkarProgress(index: 3, remaining: 1));
      gate.complete(prefs);
      await action;
      expect(notifier.state['morning']?.remaining, 1);
      expect(notifier.state['evening']?.index, 5);
      expect(jsonDecode(prefs.getString('azkar_progress_v1')!), {
        'morning': {'index': 3, 'remaining': 1},
        'evening': {'index': 5, 'remaining': 1},
      });
    });

    test('[آلي] مفضلة وقائمة وسجل وتذكيرات أذكار كلها خلف البوابة', () async {
      final oldRecord = CompletionRecord(
        categoryId: 'morning',
        categoryTitle: 'أذكار الصباح',
        completedAt: DateTime(2026, 12, 18, 6, 30),
      );
      final prefs = await seed({
        'azkar_favorites_v1': ['morning_kursi'],
        'azkar_custom_name_v1': 'قائمة عرفات',
        'azkar_custom_ids_v1': ['morning_kursi', 'morning_sayyid'],
        'azkar_history_v1': jsonEncode([oldRecord.toJson()]),
        'azkar_reminders_v1': jsonEncode(const AzkarReminderSettings(
                morningEnabled: true, morningHour: 5, morningMinute: 30)
            .toJson()),
      });
      final before = {
        for (final k in prefs.getKeys()) k: prefs.get(k).toString(),
      };
      final gate = Completer<SharedPreferences>();
      final favorites = AzkarFavoritesNotifier(prefsLoader: () => gate.future);
      final custom = CustomListNotifier(prefsLoader: () => gate.future);
      final history = AzkarHistoryNotifier(prefsLoader: () => gate.future);
      final reminders = AzkarRemindersNotifier(prefsLoader: () => gate.future);
      final actions = [
        favorites.toggle('morning_sayyid'),
        custom.save(name: 'جديدة', ids: const ['morning_kursi']),
        history.add(CompletionRecord(
          categoryId: 'evening',
          categoryTitle: 'أذكار المساء',
          completedAt: DateTime(2026, 12, 19, 17),
        )),
        // تحويل على المحمَّل: المساء وحده يتغير والصباح المحفوظ
        // لا تدهسه افتراضيات لقطة ما قبل التحميل.
        reminders.update((c) => c.copyWith(
            eveningEnabled: true, eveningHour: 16, eveningMinute: 45)),
      ];
      await Future<void>.delayed(Duration.zero);
      expect(
          {for (final k in prefs.getKeys()) k: prefs.get(k).toString()}, before,
          reason: 'صفر كتابات قبل التحميل');
      gate.complete(prefs);
      await Future.wait(actions);
      expect(favorites.state, ['morning_kursi', 'morning_sayyid']);
      expect(custom.state.name, 'جديدة');
      expect(history.state.map((r) => r.categoryId), ['evening', 'morning']);
      expect(reminders.state.eveningHour, 16);
      expect(reminders.state.morningHour, 5);
    });

    test('[آلي] سبحة: كتابات متزامنة قبل التحميل تُرفض ثم تعمل بعده', () async {
      final raw = jsonEncode([
        const TasbeehSession(
                id: 'subhanallah',
                dhikrText: 'سبحان الله',
                count: 17,
                goal: 33,
                totalCount: 500,
                completedRounds: 15)
            .toJson(),
      ]);
      final prefs = await seed({'tasbeeh_sessions_v1': raw});
      final gate = Completer<SharedPreferences>();
      final notifier = TasbeehNotifier(prefsLoader: () => gate.future);
      expect(notifier.increment(), isFalse);
      notifier.setHaptics(false);
      notifier.selectSession('x');
      notifier.addCustomSession('ذكر');
      notifier.resetCount();
      await Future<void>.delayed(Duration.zero);
      expect(prefs.getString('tasbeeh_sessions_v1'), raw);
      expect(prefs.getKeys(), {'tasbeeh_sessions_v1'});

      gate.complete(prefs);
      expect(await notifier.loadReady, isTrue);
      expect(notifier.state.active?.count, 17);
      notifier.increment();
      expect(notifier.state.active?.count, 18);
      expect(notifier.state.active?.totalCount, 501);
    });
  });

  group('E6 فشل التحميل لا يفتح البوابة', () {
    test('[آلي] فشل قراءة: لا كتابة ولا حالة مخترعة والمحفوظ بتاتاً', () async {
      final raw = jsonEncode([
        const QuranFavorite(surahNumber: 2, surahName: 'البقرة').toJson(),
      ]);
      final prefs = await seed({'quran_favorites_v1': raw});
      final notifier = FavoritesNotifier(prefsLoader: failingLoader);
      expect(await notifier.loadReady, isFalse);
      await notifier
          .toggle(const QuranFavorite(surahNumber: 18, surahName: 'الكهف'));
      expect(notifier.state, isEmpty);
      expect(prefs.getString('quran_favorites_v1'), raw);
    });

    test('[آلي] جذر غير مقروء أو نوع جذر خاطئ: تجميد لا محو', () async {
      final prefs = await seed({
        'azkar_progress_v1': '{"morning": {"index": 3',
        'azkar_history_v1': '{"not": "a list"}',
        'quran_favorites_v1': '42',
        'azkar_reminders_v1': '[1,2]',
      });
      final progress = AzkarProgressNotifier();
      final history = AzkarHistoryNotifier();
      final favorites = FavoritesNotifier();
      final reminders = AzkarRemindersNotifier();
      for (final ready in [
        progress.loadReady,
        history.loadReady,
        favorites.loadReady,
        reminders.loadReady,
      ]) {
        expect(await ready, isFalse);
      }
      await progress.save(
          'morning', const AzkarProgress(index: 0, remaining: 1));
      await history.add(CompletionRecord(
          categoryId: 'morning',
          categoryTitle: 'الصباح',
          completedAt: DateTime(2026, 12, 19)));
      await favorites
          .toggle(const QuranFavorite(surahNumber: 18, surahName: 'الكهف'));
      await reminders.update((c) => const AzkarReminderSettings());
      expect(prefs.getString('azkar_progress_v1'), '{"morning": {"index": 3');
      expect(prefs.getString('azkar_history_v1'), '{"not": "a list"}');
      expect(prefs.getString('quran_favorites_v1'), '42');
      expect(prefs.getString('azkar_reminders_v1'), '[1,2]');
    });

    test('[آلي] سبحة بجذر تالف: فشل ظاهر وجلساتها لا تُصفَّر', () async {
      final prefs = await seed({
        'tasbeeh_sessions_v1': '[{"id": "subhanallah", "count": 17',
        'tasbeeh_daily_log_v1': '{"2026-12-19": 40}',
      });
      final notifier = TasbeehNotifier();
      expect(await notifier.loadReady, isFalse);
      await Future<void>.delayed(Duration.zero);
      expect(notifier.state.loadFailed, isTrue);
      expect(notifier.state.loaded, isFalse);
      expect(notifier.increment(), isFalse);
      notifier.setHaptics(false);
      notifier.addCustomSession('ذكر');
      await Future<void>.delayed(Duration.zero);
      expect(prefs.getString('tasbeeh_sessions_v1'),
          '[{"id": "subhanallah", "count": 17');
      expect(prefs.getString('tasbeeh_daily_log_v1'), '{"2026-12-19": 40}');
      expect(prefs.getKeys(), {'tasbeeh_sessions_v1', 'tasbeeh_daily_log_v1'});
    });

    test('[آلي] جلسات حاضرة بلا مقروءة تجمّد، وقائمة فارغة أول مرة', () async {
      var prefs = await seed({'tasbeeh_sessions_v1': '[42, "x"]'});
      var notifier = TasbeehNotifier();
      expect(await notifier.loadReady, isFalse);
      expect(prefs.getString('tasbeeh_sessions_v1'), '[42, "x"]');

      prefs = await seed({'tasbeeh_sessions_v1': '[]'});
      notifier = TasbeehNotifier();
      expect(await notifier.loadReady, isTrue);
      expect(notifier.state.sessions, hasLength(presetDhikrs.length));
    });
  });
  group('E11 إعدادات الصلاة: حقل حقل ونطاقات', () {
    Map<String, dynamic> corrupt(Map<String, dynamic> changes) =>
        {...soundSettings.toJson(), ...changes};

    test('[آلي] حقل تالف واحد لا يسقط الإعدادات ولا دمنهور', () {
      for (final changes in [
        {'notificationsEnabled': 'نعم'},
        {'bypassDoNotDisturb': 1},
        {'gpsLabel': 42},
        {'school': 'شافعي'},
        {'tuneMinutes': 'كثير'},
        {'perPrayer': 7},
        {'locationMode': 9},
      ]) {
        final settings = PrayerSettings.fromJson(corrupt(changes));
        expect(settings.governorateId, 'beheira', reason: '$changes');
        expect(settings.methodId, 5, reason: '$changes');
        expect(settings.effectiveLocation.label, contains('دمنهور'));
      }
      final one =
          PrayerSettings.fromJson(corrupt({'notificationsEnabled': 'نعم'}));
      expect(one.notificationsEnabled, isTrue, reason: 'افتراضي الحقل وحده');
      expect(one.tuneMinutes, soundSettings.tuneMinutes);
      expect(one.perPrayer[PrayerKey.fajr]?.iqamaMinutes, 20);
      expect(one.gpsLatitude, 31.0341);
    });

    test('[آلي] محافظة وطريقة مجهولتان لافتراضي حقليهما فقط', () {
      final settings = PrayerSettings.fromJson(
          corrupt({'governorateId': 'atlantis', 'methodId': 99}));
      expect(settings.governorateId, 'cairo');
      expect(settings.methodId, 5);
      expect(settings.tuneMinutes, soundSettings.tuneMinutes);
      expect(settings.perPrayer[PrayerKey.fajr]?.preAlertMinutes, 5);

      expect(PrayerSettings.fromJson(corrupt({'methodId': '3'})).methodId, 5,
          reason: 'نوع خاطئ لا تخمين');
      expect(PrayerSettings.fromJson(corrupt({'methodId': 3})).methodId, 3,
          reason: 'طريقة صالحة من القائمة تبقى');
      expect(PrayerSettings.fromJson(corrupt({'methodId': 0})).methodId, 0);
      expect(
          PrayerSettings.fromJson(corrupt({'governorateId': 123}))
              .governorateId,
          'cairo');
      expect(PrayerSettings.fromJson(corrupt({'school': 7})).school, 0);
      expect(PrayerSettings.fromJson(corrupt({'school': 1})).school, 1);
    });

    test('[آلي] GPS مستحيل يُسقط الزوج لا يُقص للقطب، واليدوي دمنهور', () {
      for (final changes in [
        {'gpsLatitude': 999.0},
        {'gpsLatitude': -90.5},
        {'gpsLongitude': 181.0},
        {'gpsLongitude': -180.5},
        {'gpsLatitude': '31.0'},
        {'gpsLongitude': null},
      ]) {
        final settings = PrayerSettings.fromJson(
            corrupt({'locationMode': 'gps', ...changes}));
        expect(settings.hasGpsLocation, isFalse, reason: '$changes');
        expect(settings.gpsLatitude, isNull);
        expect(settings.gpsLongitude, isNull);
        expect(settings.governorateId, 'beheira');
        expect(settings.effectiveLocation.label, contains('دمنهور'));
        expect(settings.methodId, 5);
      }
      // حدود صالحة و(0,0) لا تُرفض.
      for (final coords in [
        (90.0, 180.0),
        (-90.0, -180.0),
        (0.0, 0.0),
      ]) {
        final settings = PrayerSettings.fromJson(corrupt({
          'locationMode': 'gps',
          'gpsLatitude': coords.$1,
          'gpsLongitude': coords.$2,
        }));
        expect(settings.gpsLatitude, coords.$1);
        expect(settings.gpsLongitude, coords.$2);
      }
    });

    test('[آلي] صلاة تالفة داخل perPrayer لا تمس الباقين', () {
      final json = soundSettings.toJson();
      json['perPrayer'] = {
        ...(json['perPrayer'] as Map<String, dynamic>),
        'fajr': {
          'enabled': 'x',
          'sound': 9,
          'preAlertMinutes': 999,
          'iqamaEnabled': 'y',
          'iqamaMinutes': -5,
        },
        'asr': 'تالف',
        'unknown': {'enabled': true},
      };
      json['tuneMinutes'] = {'fajr': 999, 'maghrib': -1, 'isha': 'x'};
      final settings = PrayerSettings.fromJson(json);
      final fajr = settings.perPrayer[PrayerKey.fajr]!;
      expect(fajr.enabled, isTrue);
      expect(fajr.sound, AdhanSound.fullAdhan);
      expect(fajr.preAlertMinutes, 60, reason: 'قص قائم أصلاً');
      expect(fajr.iqamaMinutes, 1);
      expect(settings.perPrayer.containsKey(PrayerKey.asr), isFalse);
      expect(settings.notificationFor(PrayerKey.asr).enabled, isTrue);
      expect(settings.perPrayer[PrayerKey.isha]?.sound, AdhanSound.silent);
      expect(settings.tuneMinutes, {PrayerKey.fajr: 30, PrayerKey.maghrib: -1});
      // صوت شروق تالف لافتراضي الشروق لا أذان كامل.
      final sunrise = PrayerNotificationSetting.fromJson(
        {'enabled': true, 'sound': 'مجهول'},
        fallback: defaultNotificationSetting(PrayerKey.sunrise),
      );
      expect(sunrise.sound, AdhanSound.shortAlert);
    });
  });

  group('E11 ساعات وسبحة وعناصر تالفة', () {
    test('[آلي] ساعة تذكير 99 لافتراضيها وحدها والطرف الآخر سليم', () {
      final settings = AzkarReminderSettings.fromJson({
        'morningEnabled': true,
        'morningHour': 99,
        'morningMinute': -1,
        'eveningEnabled': true,
        'eveningHour': 16,
        'eveningMinute': 45,
      });
      expect(settings.morningEnabled, isTrue);
      expect(settings.morningHour, 6, reason: 'لا قص مخترع إلى 23');
      expect(settings.morningMinute, 0);
      expect(settings.eveningHour, 16);
      expect(settings.eveningMinute, 45);
      expect(
          AzkarReminderSettings.fromJson(
              {'morningHour': '5', 'eveningHour': 24}).morningHour,
          6);
      expect(
          AzkarReminderSettings.fromJson({'eveningHour': 24}).eveningHour, 17);
      expect(
          AzkarReminderSettings.fromJson(
              {'morningHour': 0, 'morningMinute': 59}).morningMinute,
          59);
    });

    test('[آلي] سبحة مستحيلة حقلاً حقلاً وكبيرة سليمة بلا سقف', () {
      final bad = TasbeehSession.tryFromJson({
        'id': 'a',
        'dhikr': 'سبحان الله',
        'count': -7,
        'goal': 0,
        'total': -1,
        'rounds': 'كثير',
      })!;
      expect(bad.count, 0);
      expect(bad.goal, 33);
      expect(bad.totalCount, 0);
      expect(bad.completedRounds, 0);
      expect(
          TasbeehSession.tryFromJson({'id': 'a', 'dhikr': 'x', 'goal': -3})
              ?.goal,
          33);
      expect(TasbeehSession.tryFromJson({'dhikr': 'x'}), isNull);
      expect(TasbeehSession.tryFromJson({'id': 'a', 'dhikr': 4}), isNull);
      expect(TasbeehSession.tryFromJson('x'), isNull);

      const big = TasbeehSession(
          id: 'custom_1',
          dhikrText: 'أستغفر الله',
          count: 12345,
          goal: 100000,
          totalCount: 987654,
          completedRounds: 321);
      expect(TasbeehSession.tryFromJson(big.toJson())?.toJson(), big.toJson());
    });

    test('[آلي] سجل يومي: يوم تالف يُسقط وحده', () {
      expect(
        dailyLogFromJson({
          '2026-12-19': 40,
          '2026-12-18': -5,
          '2026-12-17': 'كثير',
          'ليس-تاريخاً': 9,
          '2026-02-30': 9,
          '2026-12-16': 0,
        }),
        {'2026-12-19': 40, '2026-12-16': 0},
      );
    });

    test('[آلي] عنصر تالف في كل قائمة يُسقط وحده لا القائمة', () async {
      final prefs = await seed({
        'quran_favorites_v1': jsonEncode([
          const QuranFavorite(surahNumber: 2, surahName: 'البقرة').toJson(),
          'تالف',
          {'surahNumber': 999, 'surahName': 'مستحيلة'},
          {'surahNumber': '18', 'surahName': 'نوع خاطئ'},
          const QuranFavorite(surahNumber: 36, surahName: 'يس', ayahNumber: 5)
              .toJson(),
        ]),
        'azkar_history_v1': jsonEncode([
          CompletionRecord(
                  categoryId: 'morning',
                  categoryTitle: 'الصباح',
                  completedAt: DateTime(2026, 12, 18))
              .toJson(),
          {
            'categoryId': 'evening',
            'categoryTitle': 'المساء',
            'completedAt': 'ليس تاريخاً'
          },
          42,
        ]),
        'azkar_progress_v1': jsonEncode({
          'morning': {'index': 3, 'remaining': 2},
          'evening': 'تالف',
          'sleep': {'index': -2, 'remaining': 0},
        }),
        'tasbeeh_sessions_v1': jsonEncode([
          const TasbeehSession(
                  id: 'a', dhikrText: 'سبحان الله', count: 17, totalCount: 500)
              .toJson(),
          {'count': 9},
          'تالف',
          const TasbeehSession(id: 'b', dhikrText: 'الحمد لله', count: 3)
              .toJson(),
        ]),
      });
      final favorites = FavoritesNotifier();
      final history = AzkarHistoryNotifier();
      final progress = AzkarProgressNotifier();
      final tasbeeh = TasbeehNotifier();
      for (final ready in [
        favorites.loadReady,
        history.loadReady,
        progress.loadReady,
        tasbeeh.loadReady,
      ]) {
        expect(await ready, isTrue);
      }
      expect(favorites.state.map((f) => f.surahNumber), [2, 36]);
      expect(history.state.map((r) => r.categoryId), ['morning'],
          reason: 'تاريخ تالف لا يخترع إكمال اليوم');
      expect(progress.state.keys.toSet(), {'morning', 'sleep'});
      expect(progress.state['morning']?.index, 3);
      expect(progress.state['sleep']?.index, 0);
      expect(progress.state['sleep']?.remaining, 1);
      expect(tasbeeh.state.sessions.map((s) => s.id), ['a', 'b']);
      expect(tasbeeh.state.sessions.first.count, 17);
      expect(prefs.getKeys(), hasLength(4),
          reason: 'التحميل المتسامح نفسه لا يكتب شيئاً');
    });

    test('[آلي] موضع قراءة: سورة مستحيلة null وآية تالفة وحدها', () {
      expect(ReadingPosition.tryFromJson({'surahNumber': 115}), isNull);
      expect(ReadingPosition.tryFromJson({'surahNumber': '2'}), isNull);
      final position = ReadingPosition.tryFromJson(
          {'surahNumber': 18, 'surahName': 4, 'ayahNumber': -3})!;
      expect(position.surahNumber, 18);
      expect(position.ayahNumber, 1);
      expect(position.surahName, '');
    });
  });
  group('E11 ظل الإعدادات الأخير الصالح', () {
    Future<ProviderContainer> settingsContainer() async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await container.read(prayerSettingsProvider.future);
      return container;
    }

    test('[آلي] كل حفظ ناجح يكتب الظل بنفس النص، والتالف يُسترجع منه',
        () async {
      final prefs = await seed({});
      var container = await settingsContainer();
      expect(
          container.read(prayerSettingsProvider).value?.governorateId, 'cairo',
          reason: 'أول تشغيل بلا محفوظ');
      await container
          .read(prayerSettingsProvider.notifier)
          .saveSettings(soundSettings);
      final primary = prefs.getString('prayer_settings_v1');
      expect(primary, jsonEncode(soundSettings.toJson()));
      expect(prefs.getString('prayer_settings_v1_shadow'), primary);

      // تلف الأصل بعد ذلك: الظل يحكم، لا القاهرة.
      await prefs.setString('prayer_settings_v1', '{"governorateId": "beh');
      container = await settingsContainer();
      final restored = container.read(prayerSettingsProvider).value!;
      expect(restored.governorateId, 'beheira');
      expect(restored.methodId, 5);
      expect(restored.toJson(), soundSettings.toJson());
      expect(prefs.getString('prayer_settings_v1'), '{"governorateId": "beh',
          reason: 'التحميل نفسه لا يكتب؛ الشفاء عند أول حفظ');
      await container
          .read(prayerSettingsProvider.notifier)
          .saveSettings(restored);
      expect(prefs.getString('prayer_settings_v1'), primary);
    });

    test('[آلي] أصل مفقود وظل صالح، وأصل مقروء لا يتجاوزه ظل أقدم', () async {
      var prefs = await seed({
        'prayer_settings_v1_shadow': jsonEncode(soundSettings.toJson()),
      });
      var container = await settingsContainer();
      expect(container.read(prayerSettingsProvider).value?.governorateId,
          'beheira');

      // أصل مقروء بحقل تالف واحد أحدث من الظل: المتسامح يحكم.
      prefs = await seed({
        'prayer_settings_v1': jsonEncode(
            {...soundSettings.toJson(), 'notificationsEnabled': 'نعم'}),
        'prayer_settings_v1_shadow':
            jsonEncode(const PrayerSettings().toJson()),
      });
      container = await settingsContainer();
      expect(container.read(prayerSettingsProvider).value?.governorateId,
          'beheira');
      expect(prefs.getString('prayer_settings_v1_shadow'),
          jsonEncode(const PrayerSettings().toJson()));
    });

    test('[آلي] نسختان غير مقروءتين أو فشل قراءة: لا كتابة فوقهما', () async {
      final prefs = await seed({
        'prayer_settings_v1': '{"x"',
        'prayer_settings_v1_shadow': '[1]',
      });
      final container = await settingsContainer();
      await container
          .read(prayerSettingsProvider.notifier)
          .saveSettings(soundSettings);
      expect(prefs.getString('prayer_settings_v1'), '{"x"');
      expect(prefs.getString('prayer_settings_v1_shadow'), '[1]');

      final failing = ProviderContainer(overrides: [
        prayerSettingsProvider.overrideWith(
            () => PrayerSettingsNotifier(prefsLoader: failingLoader)),
      ]);
      addTearDown(failing.dispose);
      await failing.read(prayerSettingsProvider.future);
      await failing
          .read(prayerSettingsProvider.notifier)
          .saveSettings(soundSettings);
      expect(prefs.getString('prayer_settings_v1'), '{"x"');
    });
  });

  group('شرط قبول: بيانات سليمة بلا تغيير بتاتاً', () {
    test('[آلي] إعدادات دمنهور ذهاباً وعودة بنفس الخريطة والنص', () {
      final raw = jsonEncode(soundSettings.toJson());
      final restored =
          PrayerSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      expect(restored.toJson(), soundSettings.toJson());
      expect(jsonEncode(restored.toJson()), raw);
      expect(restored.effectiveLocation.label, 'البحيرة – دمنهور');
      expect(restored.timesFingerprint, soundSettings.timesFingerprint);

      final gps = soundSettings.copyWith(locationMode: LocationMode.gps);
      expect(
          PrayerSettings.fromJson(
                  jsonDecode(jsonEncode(gps.toJson())) as Map<String, dynamic>)
              .toJson(),
          gps.toJson());
    });

    test('[آلي] كل المفاتيح السليمة: تحميل بلا كتابة وحالة بنفس الصيغ',
        () async {
      final today = dayKey(DateTime.now());
      final yesterday =
          dayKey(DateTime.now().subtract(const Duration(days: 1)));
      final values = <String, Object>{
        'prayer_settings_v1': jsonEncode(soundSettings.toJson()),
        'quran_last_position_v1': jsonEncode(const ReadingPosition(
                surahNumber: 18, surahName: 'الكهف', ayahNumber: 7)
            .toJson()),
        'quran_favorites_v1': jsonEncode([
          const QuranFavorite(
                  surahNumber: 2, surahName: 'البقرة', ayahNumber: 255)
              .toJson(),
          const QuranFavorite(surahNumber: 36, surahName: 'يس').toJson(),
        ]),
        'quran_font_size_v1': 30.0,
        'azkar_favorites_v1': ['morning_kursi', 'morning_sayyid'],
        'azkar_custom_name_v1': 'قائمة عرفات',
        'azkar_custom_ids_v1': ['morning_sayyid', 'morning_kursi'],
        'azkar_progress_v1': jsonEncode({
          'morning': {'index': 3, 'remaining': 2},
          'evening': {'index': 5, 'remaining': 1},
        }),
        'azkar_history_v1': jsonEncode([
          CompletionRecord(
                  categoryId: 'morning',
                  categoryTitle: 'أذكار الصباح',
                  completedAt: DateTime(2026, 12, 18, 6, 30))
              .toJson(),
        ]),
        'azkar_font_size_v1': 28.0,
        'azkar_reminders_v1': jsonEncode(const AzkarReminderSettings(
                morningEnabled: true,
                morningHour: 5,
                morningMinute: 30,
                eveningEnabled: true,
                eveningHour: 16,
                eveningMinute: 45)
            .toJson()),
        'tasbeeh_sessions_v1': jsonEncode([
          const TasbeehSession(
                  id: 'subhanallah',
                  dhikrText: 'سبحان الله',
                  count: 17,
                  goal: 33,
                  totalCount: 500,
                  completedRounds: 15)
              .toJson(),
          const TasbeehSession(
                  id: 'custom_1',
                  dhikrText: 'أستغفر الله',
                  count: 999,
                  goal: 1000,
                  totalCount: 4321,
                  completedRounds: 4)
              .toJson(),
        ]),
        'tasbeeh_active_id_v1': 'custom_1',
        'tasbeeh_daily_log_v1': jsonEncode({yesterday: 120, today: 40}),
        'tasbeeh_haptics_v1': false,
        'tasbeeh_sound_v1': true,
      };
      final prefs = await seed(values);
      final before = {for (final k in prefs.getKeys()) k: prefs.get(k)};

      final container = ProviderContainer();
      addTearDown(container.dispose);
      final settings = await container.read(prayerSettingsProvider.future);
      final position = LastPositionNotifier();
      final quranFavorites = FavoritesNotifier();
      final quranFont = QuranFontSizeNotifier();
      final azkarFavorites = AzkarFavoritesNotifier();
      final custom = CustomListNotifier();
      final progress = AzkarProgressNotifier();
      final history = AzkarHistoryNotifier();
      final azkarFont = AzkarFontSizeNotifier();
      final reminders = AzkarRemindersNotifier();
      final tasbeeh = TasbeehNotifier();
      for (final ready in [
        position.loadReady,
        quranFavorites.loadReady,
        quranFont.loadReady,
        azkarFavorites.loadReady,
        custom.loadReady,
        progress.loadReady,
        history.loadReady,
        azkarFont.loadReady,
        reminders.loadReady,
        tasbeeh.loadReady,
      ]) {
        expect(await ready, isTrue);
      }

      // التحميل وحده صفر كتابات: نفس المفاتيح ونفس القيم.
      expect(prefs.getKeys(), before.keys.toSet());
      for (final entry in before.entries) {
        expect(prefs.get(entry.key), entry.value, reason: entry.key);
      }
      // والحالة تُعيد إنتاج الصيغ المحفوظة نفسها.
      expect(jsonEncode(settings.toJson()), values['prayer_settings_v1']);
      expect(jsonEncode(position.state!.toJson()),
          values['quran_last_position_v1']);
      expect(jsonEncode([for (final f in quranFavorites.state) f.toJson()]),
          values['quran_favorites_v1']);
      expect(quranFont.state, 30);
      expect(azkarFavorites.state, values['azkar_favorites_v1']);
      expect(custom.state.name, 'قائمة عرفات');
      expect(custom.state.ids, values['azkar_custom_ids_v1']);
      expect(jsonEncode(progress.state.map((k, v) => MapEntry(k, v.toJson()))),
          values['azkar_progress_v1']);
      expect(jsonEncode([for (final r in history.state) r.toJson()]),
          values['azkar_history_v1']);
      expect(azkarFont.state, 28);
      expect(
          jsonEncode(reminders.state.toJson()), values['azkar_reminders_v1']);
      expect(jsonEncode([for (final s in tasbeeh.state.sessions) s.toJson()]),
          values['tasbeeh_sessions_v1']);
      expect(tasbeeh.state.activeId, 'custom_1');
      expect(tasbeeh.state.dailyLog, {yesterday: 120, today: 40});
      expect(tasbeeh.state.hapticsEnabled, isFalse);
      expect(tasbeeh.state.soundEnabled, isTrue);
    });

    test('[آلي] أول تشغيل فارغ: كل البوابات تنجح والكتابات تعمل', () async {
      final prefs = await seed({});
      final favorites = FavoritesNotifier();
      final progress = AzkarProgressNotifier();
      final tasbeeh = TasbeehNotifier();
      expect(await favorites.loadReady, isTrue);
      expect(await progress.loadReady, isTrue);
      expect(await tasbeeh.loadReady, isTrue);
      await favorites
          .toggle(const QuranFavorite(surahNumber: 18, surahName: 'الكهف'));
      await progress.save(
          'morning', const AzkarProgress(index: 1, remaining: 2));
      tasbeeh.increment();
      await Future<void>.delayed(Duration.zero);
      expect(
          prefs.getString('quran_favorites_v1'), contains('"surahNumber":18'));
      expect(prefs.getString('azkar_progress_v1'), contains('"morning"'));
      expect(tasbeeh.state.active?.count, 1);
    });
  });

  group('E6 جلسة الأذكار على الشاشة', () {
    const items = [
      DhikrItem(id: 'a', text: 'ذكر أول', repeat: 3, source: 'مصدر'),
      DhikrItem(id: 'b', text: 'ذكر ثانٍ', repeat: 5, source: 'مصدر'),
      DhikrItem(id: 'c', text: 'ذكر ثالث', repeat: 1, source: 'مصدر'),
    ];

    testWidgets('[محاكاة] لا تبدأ من صفر قبل وصول التقدم، ثم تستأنف منه',
        (tester) async {
      final prefs = await seed({
        'azkar_progress_v1': jsonEncode({
          'morning': {'index': 1, 'remaining': 2},
        }),
      });
      final gate = Completer<SharedPreferences>();
      final progress = AzkarProgressNotifier(prefsLoader: () => gate.future);
      await tester.pumpWidget(ProviderScope(
        overrides: [azkarProgressProvider.overrideWith((ref) => progress)],
        child: const MaterialApp(
          home: AzkarSessionScreen(
              sessionId: 'morning', title: 'أذكار الصباح', items: items),
        ),
      ));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.textContaining('الذكر 1'), findsNothing);
      expect(find.text('ذكر أول'), findsNothing);

      gate.complete(prefs);
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('الذكر 2 من 3'), findsOneWidget);
      expect(find.text('ذكر ثانٍ'), findsOneWidget);
      expect(find.text('2'), findsOneWidget, reason: 'المتبقي المحفوظ');
    });

    testWidgets('[محاكاة] فشل تحميل التقدم رسالة صادقة لا جلسة من صفر',
        (tester) async {
      final prefs = await seed({'azkar_progress_v1': '{"morning"'});
      await tester.pumpWidget(const ProviderScope(
        child: MaterialApp(
          home: AzkarSessionScreen(
              sessionId: 'morning', title: 'أذكار الصباح', items: items),
        ),
      ));
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('لم نلمس بياناتك'), findsOneWidget);
      expect(find.text('ذكر أول'), findsNothing);
      expect(prefs.getString('azkar_progress_v1'), '{"morning"');
    });
  });
  group('E6 شاشات أخرى لا تبدأ من فراغ', () {
    testWidgets('[محاكاة] محرر القائمة ينتظر قائمة المستخدم لا فارغة',
        (tester) async {
      final prefs = await seed({
        'azkar_custom_name_v1': 'قائمة عرفات',
        'azkar_custom_ids_v1': ['morning_kursi'],
      });
      final gate = Completer<SharedPreferences>();
      final custom = CustomListNotifier(prefsLoader: () => gate.future);
      await tester.pumpWidget(ProviderScope(
        overrides: [azkarCustomListProvider.overrideWith((ref) => custom)],
        child: const MaterialApp(home: CustomListScreen()),
      ));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byType(TextField), findsNothing);

      gate.complete(prefs);
      await tester.pump();
      await tester.pump();
      expect(find.text('قائمة عرفات'), findsOneWidget);
    });

    testWidgets('[محاكاة] سبحة بجذر تالف رسالة صادقة لا عدّاد من صفر',
        (tester) async {
      await seed({'tasbeeh_sessions_v1': '[{"id"'});
      await tester.pumpWidget(const ProviderScope(
        child: MaterialApp(home: TasbeehScreen()),
      ));
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('لم نلمس بياناتك'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });
  });
}
