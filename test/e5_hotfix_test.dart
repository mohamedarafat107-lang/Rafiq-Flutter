import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rafiq/core/services/prayer_times_service.dart';
import 'package:rafiq/features/prayer/prayer_logic.dart';
import 'package:rafiq/features/prayer/prayer_models.dart';
import 'package:rafiq/shared/models/prayer_time.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// اختبارات الإصلاح العاجل E5: فشل الجلب لا يلمس الجدولة، بديل الجلب
/// اليومي عند خطأ سيرفر الشهر، وتمييز خطأ السيرفر من انقطاع النت.
/// عميل HTTP وهمي بالكامل — لا شبكة حقيقية في الاختبارات.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const settings = PrayerSettings(governorateId: 'beheira');

  Map<String, dynamic> dayJson(DateTime date) => {
    'timings': {
      'Fajr': '05:16',
      'Sunrise': '06:50',
      'Dhuhr': '11:54',
      'Asr': '14:40',
      'Maghrib': '16:58',
      'Isha': '18:22',
    },
    'date': {
      'gregorian': {'date': aladhanTimingsDate(date)},
      'hijri': {
        'day': '1',
        'month': {'ar': 'رجب'},
        'year': '1448',
      },
    },
  };

  DateTime dateFromTimingsPath(String path) {
    final parts = path.split('/').last.split('-');
    return DateTime(
      int.parse(parts[2]),
      int.parse(parts[1]),
      int.parse(parts[0]),
    );
  }

  // http.Response بلا charset يرمّز latin1 فيرمي على العربية (رجب)
  // داخل العميل الوهمي، فتُبتلع كخطأ سيرفر ويبدو البديل فاشلاً.
  http.Response jsonResponse(Object body) => http.Response(
    jsonEncode(body),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  PrayerTimesService service(http.Client client) =>
      PrayerTimesService(client: client, fallbackBatchInterval: Duration.zero);

  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('قرار المزامنة E5', () {
    test('تجريبي لا يلمس شيئاً مهما كانت التذكيرات', () {
      for (final morning in [true, false]) {
        expect(
          prayerSyncAction(
            source: PrayerTimesSource.demo,
            notificationsEnabled: true,
            azkarMorningEnabled: morning,
            azkarEveningEnabled: true,
          ),
          PrayerSyncAction.keepExisting,
        );
      }
      // إطفاء إشعارات الصلاة وحده أثناء التجريبي لا يلغي كلياً أيضاً:
      // خطة أذكار فقط كانت ستلغي أذاناً صالحاً كـ«زائد».
      expect(
        prayerSyncAction(
          source: PrayerTimesSource.demo,
          notificationsEnabled: false,
          azkarMorningEnabled: true,
          azkarEveningEnabled: false,
        ),
        PrayerSyncAction.keepExisting,
      );
    });
    test('الإلغاء الكلي لتعطيل كل شيء صراحة فقط', () {
      for (final source in PrayerTimesSource.values) {
        expect(
          prayerSyncAction(
            source: source,
            notificationsEnabled: false,
            azkarMorningEnabled: false,
            azkarEveningEnabled: false,
          ),
          PrayerSyncAction.cancelAllExplicitly,
        );
      }
    });
    test('بيانات فعلية تُزامن شبكة ومحفوظاً', () {
      for (final source in [
        PrayerTimesSource.network,
        PrayerTimesSource.cache,
      ]) {
        expect(
          prayerSyncAction(
            source: source,
            notificationsEnabled: true,
            azkarMorningEnabled: false,
            azkarEveningEnabled: false,
          ),
          PrayerSyncAction.syncPlan,
        );
      }
    });
  });

  group('منطق البديل النقي', () {
    test('بديل عند 5xx وغير الصالح فقط، لا 429 ولا انقطاع', () {
      expect(
        prayerFallbackAllowed(statusCode: 500, invalidResponse: false),
        isTrue,
      );
      expect(
        prayerFallbackAllowed(statusCode: 200, invalidResponse: true),
        isTrue,
      );
      expect(
        prayerFallbackAllowed(statusCode: 429, invalidResponse: false),
        isFalse,
      );
      expect(
        prayerFallbackAllowed(statusCode: 404, invalidResponse: false),
        isFalse,
      );
      expect(
        prayerFallbackAllowed(statusCode: null, invalidResponse: false),
        isFalse,
      );
    });
    test('تواريخ الشهر وصيغة اليوم واكتمال الشهر', () {
      expect(datesOfMonth(2026, 2).length, 28);
      expect(datesOfMonth(2028, 2).length, 29);
      expect(aladhanTimingsDate(DateTime(2026, 12, 7)), '07-12-2026');
      DayPrayers day(int d) => DayPrayers(
        date: DateTime(2026, 2, d),
        prayers: const [],
        cityLabel: '',
        source: PrayerTimesSource.network,
      );
      final full = [for (var d = 1; d <= 28; d++) day(d)];
      expect(isCompleteMonth(full, 2026, 2), isTrue);
      expect(isCompleteMonth(full.sublist(1), 2026, 2), isFalse);
      expect(isCompleteMonth([...full.sublist(1), day(2)], 2026, 2), isFalse);
    });
    test('رسائل السبب مميزة', () {
      expect(
        prayerFailureReason(PrayerFetchFailure.serverError),
        contains('سيرفر'),
      );
      expect(
        prayerFailureReason(PrayerFetchFailure.noConnection),
        contains('اتصال'),
      );
    });
  });

  group('خدمة المواقيت بعميل وهمي', () {
    test('500 شهري ثم شهر يومي مكتمل بتزامن محدود ويُخزن', () async {
      var requests = 0;
      var inFlight = 0;
      var maxInFlight = 0;
      final client = MockClient((request) async {
        requests++;
        if (request.url.path.contains('/calendar/')) {
          return http.Response('{"code":500}', 500);
        }
        inFlight++;
        if (inFlight > maxInFlight) maxInFlight = inFlight;
        await Future<void>.delayed(const Duration(milliseconds: 10));
        inFlight--;
        final date = dateFromTimingsPath(request.url.path);
        expect(request.url.queryParameters['method'], '5');
        expect(request.url.queryParameters['latitude'], '31.034100');
        return jsonResponse({'data': dayJson(date)});
      });

      final result = await service(client).fetchMonth(settings, 2026, 2);
      expect(result.source, PrayerTimesSource.network);
      expect(result.failure, isNull);
      expect(result.days.length, 28);
      expect(result.days.first.prayers.length, 6);
      expect(requests, 1 + 28);
      expect(maxInFlight, lessThanOrEqualTo(5));

      // نفس الكاش: انقطاع لاحق يرجع بالمحفوظ موسوماً بانقطاع لا سيرفر.
      final offline = MockClient(
        (_) async => throw const SocketException('offline'),
      );
      final cached = await service(offline).fetchMonth(settings, 2026, 2);
      expect(cached.source, PrayerTimesSource.cache);
      expect(cached.failure, PrayerFetchFailure.noConnection);
      expect(cached.days.length, 28);
    });

    test('انقطاع النت: تجريبي موسوم وطلب واحد بلا بديل', () async {
      var requests = 0;
      final client = MockClient((_) async {
        requests++;
        throw const SocketException('offline');
      });
      final result = await service(client).fetchMonth(settings, 2026, 12);
      expect(result.source, PrayerTimesSource.demo);
      expect(result.failure, PrayerFetchFailure.noConnection);
      expect(requests, 1);
    });

    test('429: خطأ سيرفر بلا إغراق بديل', () async {
      var requests = 0;
      final client = MockClient((_) async {
        requests++;
        return http.Response('rate limited', 429);
      });
      final result = await service(client).fetchMonth(settings, 2026, 12);
      expect(result.source, PrayerTimesSource.demo);
      expect(result.failure, PrayerFetchFailure.serverError);
      expect(requests, 1);
    });

    test('فشل يوم في البديل يرفض الشهر الناقص ويتوقف مبكراً', () async {
      var requests = 0;
      final client = MockClient((request) async {
        requests++;
        if (request.url.path.contains('/calendar/')) {
          return http.Response('{}', 500);
        }
        final date = dateFromTimingsPath(request.url.path);
        if (date.day == 3) return http.Response('{}', 500);
        return jsonResponse({'data': dayJson(date)});
      });
      final result = await service(client).fetchMonth(settings, 2026, 12);
      expect(result.source, PrayerTimesSource.demo);
      expect(result.failure, PrayerFetchFailure.serverError);
      expect(requests, lessThanOrEqualTo(1 + 5));
    });

    test('رد شهري غير صالح يستحق البديل، والشهري السليم لا بديل معه', () async {
      var invalidRequests = 0;
      final invalid = MockClient((request) async {
        invalidRequests++;
        if (request.url.path.contains('/calendar/')) {
          return http.Response('not json', 200);
        }
        final date = dateFromTimingsPath(request.url.path);
        return jsonResponse({'data': dayJson(date)});
      });
      final recovered = await service(invalid).fetchMonth(settings, 2026, 2);
      expect(recovered.source, PrayerTimesSource.network);
      expect(invalidRequests, 1 + 28);

      SharedPreferences.setMockInitialValues({});
      var okRequests = 0;
      final ok = MockClient((request) async {
        okRequests++;
        return jsonResponse({
          'data': [dayJson(DateTime(2026, 12, 17))],
        });
      });
      final direct = await service(ok).fetchMonth(settings, 2026, 12);
      expect(direct.source, PrayerTimesSource.network);
      expect(okRequests, 1);
    });
  });
}
