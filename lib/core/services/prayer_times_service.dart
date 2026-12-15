import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../shared/models/prayer_time.dart';

/// خدمة مواقيت الصلاة: Aladhan بطريقة مصر (5 — الهيئة المصرية العامة للمساحة).
/// المدينة الافتراضية القاهرة في هذه المرحلة، وGPS يأتي في مرحلة المواقيت.
/// عند فشل الشبكة تُرجع بيانات تجريبية موسومة isDemo=true صراحة.
class PrayerTimesService {
  PrayerTimesService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const String defaultCity = 'Cairo';
  static const String defaultCityLabel = 'القاهرة';
  static const int egyptMethod = 5;

  Future<DayPrayers> fetchToday() async {
    try {
      final uri = Uri.https('api.aladhan.com', '/v1/timingsByCity', {
        'city': defaultCity,
        'country': 'Egypt',
        'method': '$egyptMethod',
      });
      final response =
          await _client.get(uri).timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) {
        return _demo();
      }
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      final data = body['data'] as Map<String, dynamic>?;
      final timings = data?['timings'] as Map<String, dynamic>?;
      if (timings == null) return _demo();

      final now = DateTime.now();
      DateTime parse(String key) {
        // الصيغة "05:09" وقد تحمل لاحقة منطقة زمنية بين قوسين.
        final raw = (timings[key] as String).split(' ').first;
        final parts = raw.split(':');
        return DateTime(
          now.year,
          now.month,
          now.day,
          int.parse(parts[0]),
          int.parse(parts[1]),
        );
      }

      String? hijriLabel;
      final hijri =
          (data?['date'] as Map<String, dynamic>?)?['hijri']
              as Map<String, dynamic>?;
      if (hijri != null) {
        final month = (hijri['month'] as Map<String, dynamic>?)?['ar'];
        hijriLabel = '${hijri['day']} $month ${hijri['year']} هـ';
      }

      return DayPrayers(
        cityLabel: defaultCityLabel,
        isDemo: false,
        hijriLabel: hijriLabel,
        prayers: [
          PrayerTime(name: 'الفجر', time: parse('Fajr')),
          PrayerTime(name: 'الظهر', time: parse('Dhuhr')),
          PrayerTime(name: 'العصر', time: parse('Asr')),
          PrayerTime(name: 'المغرب', time: parse('Maghrib')),
          PrayerTime(name: 'العشاء', time: parse('Isha')),
        ],
      );
    } catch (_) {
      return _demo();
    }
  }

  /// بيانات تجريبية عند غياب الشبكة — موسومة صراحة في الواجهة.
  DayPrayers _demo() {
    final now = DateTime.now();
    DateTime at(int hour, int minute) =>
        DateTime(now.year, now.month, now.day, hour, minute);
    return DayPrayers(
      cityLabel: defaultCityLabel,
      isDemo: true,
      prayers: [
        PrayerTime(name: 'الفجر', time: at(5, 9)),
        PrayerTime(name: 'الظهر', time: at(11, 49)),
        PrayerTime(name: 'العصر', time: at(14, 38)),
        PrayerTime(name: 'المغرب', time: at(16, 56)),
        PrayerTime(name: 'العشاء', time: at(18, 19)),
      ],
    );
  }
}
