import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rafiq/core/services/prayer_times_service.dart';
import 'package:rafiq/core/services/quran_service.dart';
import 'package:rafiq/features/prayer/prayer_logic.dart';
import 'package:rafiq/features/prayer/prayer_models.dart';
import 'package:rafiq/features/prayer/prayer_providers.dart';
import 'package:rafiq/shared/models/prayer_time.dart';
import 'package:rafiq/shared/models/quran_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// E4 — كاش أولاً: محفوظ صالح فوراً بلا انتظار شبكة، تحديث خلفي
/// للمواقيت بنفس مسار E5، وفشل أو تجريبي لا يدهس سليماً أبداً.
/// عميل HTTP وهمي بالكامل؛ «شبكة معلّقة» بوابة لا تُفتح إلا بأمر
/// الاختبار، فإرجاع الكاش قبل فتحها إثبات فعلي لا قياس زمن هش.
/// نصوص القرآن هنا سلاسل اصطناعية للبنية فقط، لا آيات.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const settings = PrayerSettings(governorateId: 'beheira');
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final fetchedAt = DateTime(2026, 12, 1, 8, 30);

  DayPrayers cachedDay(DateTime date, {int fajrMinute = 16}) => DayPrayers(
        date: date,
        cityLabel: settings.effectiveLocation.label,
        source: PrayerTimesSource.cache,
        hijriLabel: '10 رجب 1448 هـ',
        hijriDay: 10,
        prayers: [
          for (final (key, hour, minute) in [
            (PrayerKey.fajr, 5, fajrMinute),
            (PrayerKey.sunrise, 6, 50),
            (PrayerKey.dhuhr, 11, 54),
            (PrayerKey.asr, 14, 40),
            (PrayerKey.maghrib, 16, 58),
            (PrayerKey.isha, 18, 22),
          ])
            PrayerTime(
              key: key,
              time: DateTime(date.year, date.month, date.day, hour, minute),
            ),
        ],
      );

  String monthKey(int year, int month) =>
      'prayer_month_v1_${settings.timesFingerprint}_$year-$month';

  String monthCache(int year, int month, {Set<DateTime> omit = const {}}) =>
      jsonEncode({
        'fingerprint': settings.timesFingerprint,
        'fetchedAt': fetchedAt.toIso8601String(),
        'days': [
          for (final date in datesOfMonth(year, month))
            if (!omit.contains(date)) cachedDay(date).toJson(),
        ],
      });

  /// شهور نافذة اليوم والأفق مكتملة، كما يتركها جلب ناجح فعلي.
  Map<String, Object> fullWindowCache({Set<DateTime> omit = const {}}) {
    final values = <String, Object>{};
    var cursor = DateTime(today.year, today.month);
    final end = today.add(const Duration(days: scheduleHorizonDays));
    while (!cursor.isAfter(DateTime(end.year, end.month))) {
      values[monthKey(cursor.year, cursor.month)] =
          monthCache(cursor.year, cursor.month, omit: omit);
      cursor = DateTime(cursor.year, cursor.month + 1);
    }
    return values;
  }

  Map<String, Object> withSettings(Map<String, Object> values) => {
        'prayer_settings_v1': jsonEncode(settings.toJson()),
        ...values,
      };

  http.Response jsonResponse(Object body) => http.Response(
        jsonEncode(body),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );

  /// ردّ Aladhan شهري مكتمل بفجر مختلف عن المحفوظ (5:20 لا 5:16)
  /// حتى يُرى التحديث فعلاً لا يُفترض.
  http.Response calendarResponse(Uri url) {
    final parts = url.path.split('/');
    final year = int.parse(parts[parts.length - 2]);
    final month = int.parse(parts.last);
    return jsonResponse({
      'data': [
        for (final date in datesOfMonth(year, month))
          {
            'timings': {
              'Fajr': '05:20',
              'Sunrise': '06:50',
              'Dhuhr': '11:54',
              'Asr': '14:40',
              'Maghrib': '16:58',
              'Isha': '18:22',
            },
            'date': {
              'gregorian': {'date': aladhanTimingsDate(date)},
              'hijri': {
                'day': '10',
                'month': {'ar': 'رجب'},
                'year': '1448',
              },
            },
          },
      ],
    });
  }

  ProviderContainer containerWith(http.Client client) {
    final container = ProviderContainer(overrides: [
      prayerTimesServiceProvider.overrideWithValue(
        PrayerTimesService(
            client: client, fallbackBatchInterval: Duration.zero),
      ),
    ]);
    addTearDown(container.dispose);
    return container;
  }

  Future<void> until(bool Function() condition) async {
    for (var i = 0; i < 200 && !condition(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(condition(), isTrue, reason: 'لم تصل الحالة المنتظرة');
  }

  int fajrMinute(PrayerDaysData data) =>
      data.dayOf(today)!.prayerOf(PrayerKey.fajr)!.time.minute;

  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('مواقيت — كاش أولاً وتحديث خلفي', () {
    test('كاش كامل يُعاد والشبكة معلّقة، ثم التحديث الناجح يحل محله', () async {
      SharedPreferences.setMockInitialValues(withSettings(fullWindowCache()));
      final gate = Completer<void>();
      var requests = 0;
      final container = containerWith(MockClient((request) async {
        requests++;
        await gate.future;
        return calendarResponse(request.url);
      }));

      // الشبكة لم تردّ ولن تردّ حتى تُفتح البوابة: أي انتظار لها
      // كان سيعلّق هذا السطر حتى مهلة الاختبار.
      final first = await container
          .read(prayerDaysProvider.future)
          .timeout(const Duration(seconds: 2));
      expect(first.source, PrayerTimesSource.cache);
      expect(first.failure, isNull);
      expect(first.days.length, scheduleHorizonDays + 1);
      expect(fajrMinute(first), 16);
      expect(first.dayOf(today)!.cityLabel, contains('دمنهور'));

      gate.complete();
      await until(() =>
          container.read(prayerDaysProvider).valueOrNull?.source ==
          PrayerTimesSource.network);
      final fresh = container.read(prayerDaysProvider).value!;
      expect(fajrMinute(fresh), 20);
      expect(requests, greaterThan(0));
      // التحديث وصل القرص أيضاً، بنفس المفتاح القائم.
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(monthKey(today.year, today.month)),
          contains('"minute":20'));
    });

    test('فشل الشبكة خلفياً يُبقي الكاش السليم بتاتاً ويوسم سببه', () async {
      final cache = fullWindowCache();
      SharedPreferences.setMockInitialValues(withSettings(cache));
      final container = containerWith(
        MockClient((_) async => throw const SocketException('offline')),
      );

      final first = await container.read(prayerDaysProvider.future);
      expect(first.source, PrayerTimesSource.cache);
      await until(() =>
          container.read(prayerDaysProvider).valueOrNull?.failure ==
          PrayerFetchFailure.noConnection);
      final after = container.read(prayerDaysProvider).value!;
      expect(after.source, PrayerTimesSource.cache);
      expect(fajrMinute(after), 16);
      expect(after.days.length, scheduleHorizonDays + 1);
      final prefs = await SharedPreferences.getInstance();
      for (final entry in cache.entries) {
        expect(prefs.getString(entry.key), entry.value,
            reason: 'فشل تحديث كتب فوق محفوظ سليم');
      }
    });

    test('تجريبي من تحديث خلفي لا يُنزّل محفوظاً معروضاً أبداً', () async {
      SharedPreferences.setMockInitialValues(withSettings(fullWindowCache()));
      final attempted = Completer<void>();
      final container = containerWith(MockClient((_) async {
        // أقسى صورة ممكنة: الكاش اختفى من القرص بين العرض والتحديث
        // والشبكة مقطوعة، فطريق التحديث وحده يرجع تجريبياً.
        final prefs = await SharedPreferences.getInstance();
        for (final key in prefs.getKeys().toList()) {
          if (key.startsWith('prayer_month_v1_')) await prefs.remove(key);
        }
        if (!attempted.isCompleted) attempted.complete();
        throw const SocketException('offline');
      }));

      final first = await container.read(prayerDaysProvider.future);
      expect(first.source, PrayerTimesSource.cache);
      await attempted.future;
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final after = container.read(prayerDaysProvider).value!;
      expect(after.source, PrayerTimesSource.cache);
      expect(fajrMinute(after), 16);
    });

    test('بلا كاش: شبكة كما قبل، ولا تجريبي مع نجاحها', () async {
      SharedPreferences.setMockInitialValues(withSettings({}));
      var requests = 0;
      final container = containerWith(MockClient((request) async {
        requests++;
        return calendarResponse(request.url);
      }));
      final data = await container.read(prayerDaysProvider.future);
      expect(data.source, PrayerTimesSource.network);
      expect(fajrMinute(data), 20);
      expect(requests, greaterThan(0));
    });

    test('شهر التقويم: كاش مكتمل والشبكة معلّقة، ثم تحديث', () async {
      SharedPreferences.setMockInitialValues(withSettings(fullWindowCache()));
      final gate = Completer<void>();
      final container = containerWith(MockClient((request) async {
        await gate.future;
        return calendarResponse(request.url);
      }));
      final provider =
          prayerMonthProvider((year: today.year, month: today.month));
      final first = await container
          .read(provider.future)
          .timeout(const Duration(seconds: 2));
      expect(first.source, PrayerTimesSource.cache);
      expect(first.days.length, datesOfMonth(today.year, today.month).length);
      gate.complete();
      await until(() =>
          container.read(provider).valueOrNull?.source ==
          PrayerTimesSource.network);
    });

    test('طلبا شهر متزامنان بنفس البصمة = طلب شبكة واحد', () async {
      var requests = 0;
      final service = PrayerTimesService(
        client: MockClient((request) async {
          requests++;
          await Future<void>.delayed(const Duration(milliseconds: 20));
          return calendarResponse(request.url);
        }),
        fallbackBatchInterval: Duration.zero,
      );
      final results = await Future.wait([
        service.fetchMonth(settings, today.year, today.month),
        service.fetchMonth(settings, today.year, today.month),
      ]);
      expect(requests, 1);
      expect(
          results.every((r) => r.source == PrayerTimesSource.network), isTrue);
      // بعد انتهائه طلب جديد يجلب من جديد: توحيد جارٍ لا كاش ذاكرة.
      await service.fetchMonth(settings, today.year, today.month);
      expect(requests, 2);
    });
  });

  group('مواقيت — ما لا يُعرض فورياً ولا يُمسح', () {
    PrayerTimesService offlineService() => PrayerTimesService(
          client:
              MockClient((_) async => throw const SocketException('offline')),
          fallbackBatchInterval: Duration.zero,
        );

    test('نافذة ناقصة يوماً لا تُعرض فورياً، وفشل الشبكة يرجع بها كقبل',
        () async {
      final cache = fullWindowCache(omit: {today.add(const Duration(days: 3))});
      SharedPreferences.setMockInitialValues(cache);
      final service = offlineService();
      expect(await service.cachedUpcomingDays(settings), isNull,
          reason: 'خطة مقصوصة قد تلغي أذاناً مجدولاً صالحاً');
      final fallback = await service.fetchUpcomingDays(settings);
      expect(fallback.source, PrayerTimesSource.cache);
      expect(fallback.failure, PrayerFetchFailure.noConnection);
      expect(fallback.dayOf(today), isNotNull);
      final prefs = await SharedPreferences.getInstance();
      for (final entry in cache.entries) {
        expect(prefs.getString(entry.key), entry.value);
      }
    });

    test('كاش منتهٍ لا يغطي اليوم: لا فوري، وتجريبي موسوم، وبايتاته كما هي',
        () async {
      final past = DateTime(today.year, today.month - 1);
      final cache = {
        monthKey(past.year, past.month): monthCache(past.year, past.month)
      };
      SharedPreferences.setMockInitialValues(cache);
      final service = offlineService();
      expect(await service.cachedUpcomingDays(settings), isNull);
      final data = await service.fetchUpcomingDays(settings);
      expect(data.source, PrayerTimesSource.demo);
      expect(data.failure, PrayerFetchFailure.noConnection);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(monthKey(past.year, past.month)),
          cache.values.single);
    });

    test('كاش تالف وبصمة مخالفة: لا فوري ولا مسح ولا كتابة عند الفشل',
        () async {
      final key = monthKey(today.year, today.month);
      SharedPreferences.setMockInitialValues({key: '{تالف'});
      final service = offlineService();
      expect(
          await service.cachedMonth(settings, today.year, today.month), isNull);
      final data = await service.fetchMonth(settings, today.year, today.month);
      expect(data.source, PrayerTimesSource.demo);
      var prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(key), '{تالف');

      // مواقيت إعدادات أخرى تحت هذا المفتاح لا تُعرض كأنها الحالية.
      final foreign = jsonEncode({
        'fingerprint': 'lat=0|lng=0|method=3|school=0|tune=0,0,0,0,0,0',
        'fetchedAt': fetchedAt.toIso8601String(),
        'days': [
          for (final date in datesOfMonth(today.year, today.month))
            cachedDay(date).toJson(),
        ],
      });
      SharedPreferences.setMockInitialValues({key: foreign});
      expect(
          await service.cachedMonth(settings, today.year, today.month), isNull);
      prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(key), foreign);
    });

    test('سليم يمر بلا تغيير: أوقات وموقع وهجري ووقت جلب وبايتات', () async {
      final cache = fullWindowCache();
      SharedPreferences.setMockInitialValues(cache);
      final service = offlineService();
      final data = (await service.cachedUpcomingDays(settings))!;
      final day = data.dayOf(today)!;
      expect(day.cityLabel, settings.effectiveLocation.label);
      expect(day.hijriLabel, '10 رجب 1448 هـ');
      expect(day.hijriDay, 10);
      expect(data.fetchedAt, fetchedAt);
      expect(
        [
          for (final p in day.prayers)
            '${p.key.name} ${p.time.hour}:${p.time.minute}'
        ],
        [
          'fajr 5:16',
          'sunrise 6:50',
          'dhuhr 11:54',
          'asr 14:40',
          'maghrib 16:58',
          'isha 18:22'
        ],
      );
      final prefs = await SharedPreferences.getInstance();
      for (final entry in cache.entries) {
        expect(prefs.getString(entry.key), entry.value);
      }
    });
  });

  group('قرآن — ثابت، فمحفوظ صالح بلا شبكة أصلاً', () {
    List<Map<String, Object>> surahListJson() => [
          for (var n = 1; n <= 114; n++)
            {
              'number': n,
              'name': 'سورة اصطناعية $n',
              'englishName': 'S$n',
              'numberOfAyahs': n == 1 ? 3 : 10,
              'revelationType': 'Meccan',
            },
        ];

    const info = SurahInfo(
      number: 1,
      name: 'سورة اصطناعية 1',
      englishName: 'S1',
      numberOfAyahs: 3,
      revelationType: 'Meccan',
    );
    final ayahsJson = [
      for (var n = 1; n <= 3; n++)
        {'numberInSurah': n, 'text': 'نص-اصطناعي-$n', 'juz': 1},
    ];

    test('قائمة ونص محفوظان: صفر طلبات شبكة، ووسم كاش ونص بتاتاً', () async {
      SharedPreferences.setMockInitialValues({
        'quran_surahs_v1': jsonEncode(surahListJson()),
        'quran_surah_1_uthmani_v1': jsonEncode(ayahsJson),
      });
      var requests = 0;
      final service = QuranService(client: MockClient((_) async {
        requests++;
        throw const SocketException('offline');
      }));
      final list = await service.fetchSurahs();
      expect(list.fromCache, isTrue);
      expect(list.surahs.length, 114);
      final text = await service.fetchSurah(info);
      expect(text.fromCache, isTrue);
      expect([for (final a in text.ayahs) a.text],
          ['نص-اصطناعي-1', 'نص-اصطناعي-2', 'نص-اصطناعي-3']);
      expect(requests, 0, reason: 'ثابت محفوظ لا يُعاد جلبه كل فتح');
    });

    test('بلا كاش: شبكة كما قبل وتخزين، والفتح التالي بلا شبكة', () async {
      var requests = 0;
      final service = QuranService(client: MockClient((request) async {
        requests++;
        return request.url.path == '/v1/surah'
            ? jsonResponse({'data': surahListJson()})
            : jsonResponse({
                'data': {'ayahs': ayahsJson}
              });
      }));
      expect((await service.fetchSurahs()).fromCache, isFalse);
      expect((await service.fetchSurah(info)).fromCache, isFalse);
      expect(requests, 2);
      expect((await service.fetchSurahs()).fromCache, isTrue);
      expect((await service.fetchSurah(info)).fromCache, isTrue);
      expect(requests, 2);
    });

    test('كاش ناقص أو تالف لا يُعرض ولا يُمسح، وردّ شبكي ناقص لا يدهسه',
        () async {
      final incomplete = jsonEncode(ayahsJson.take(2).toList());
      SharedPreferences.setMockInitialValues({
        'quran_surah_1_uthmani_v1': incomplete,
        'quran_surahs_v1': '{تالف',
      });
      final offline = QuranService(
        client: MockClient((_) async => throw const SocketException('offline')),
      );
      await expectLater(
          offline.fetchSurah(info), throwsA(isA<QuranOfflineException>()));
      await expectLater(
          offline.fetchSurahs(), throwsA(isA<QuranOfflineException>()));
      var prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('quran_surah_1_uthmani_v1'), incomplete);
      expect(prefs.getString('quran_surahs_v1'), '{تالف');

      // ردّ ناقص من السيرفر أيضاً: لا عرض ولا تخزين فوق الموجود.
      final broken = QuranService(
        client: MockClient((_) async => jsonResponse({
              'data': {'ayahs': ayahsJson.take(2).toList()}
            })),
      );
      await expectLater(
          broken.fetchSurah(info), throwsA(isA<QuranOfflineException>()));
      prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('quran_surah_1_uthmani_v1'), incomplete);
    });

    test('مختل التسلسل بنفس العدد لا يُعرض، وردّ صالح كامل يشفي الكاش',
        () async {
      SharedPreferences.setMockInitialValues({
        'quran_surah_1_uthmani_v1': jsonEncode([
          ayahsJson[0],
          ayahsJson[0],
          ayahsJson[2],
        ]),
      });
      var requests = 0;
      final service = QuranService(client: MockClient((_) async {
        requests++;
        return jsonResponse({
          'data': {'ayahs': ayahsJson}
        });
      }));
      final text = await service.fetchSurah(info);
      expect(requests, 1, reason: 'مختل بنفس العدد ليس صالحاً للعرض');
      expect(text.fromCache, isFalse);
      expect([for (final a in text.ayahs) a.numberInSurah], [1, 2, 3]);
      expect((await service.fetchSurah(info)).fromCache, isTrue);
      expect(requests, 1);
    });
  });
}
