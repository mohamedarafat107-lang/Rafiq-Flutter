import 'package:flutter_test/flutter_test.dart';
import 'package:rafiq/features/qibla/qibla_math.dart';
import 'package:rafiq/features/tasbeeh/tasbeeh_models.dart';

/// اختبارات منطق المرحلة الخامسة (قبلة + سبحة) — دوال نقية فقط.
/// القيم المرجعية حُسبت مستقلاً (Python) قبل كتابة الكود.
void main() {
  group('اتجاه القبلة والمسافة', () {
    test('القاهرة ≈ 136.1° و1287 كم', () {
      expect(qiblaBearingDegrees(30.0444, 31.2357), closeTo(136.14, 0.1));
      expect(distanceToKaabaKm(30.0444, 31.2357), closeTo(1287.2, 2));
    });

    test('الإسكندرية ≈ 135.4° وأسوان ≈ 111.3°', () {
      expect(qiblaBearingDegrees(31.2001, 29.9187), closeTo(135.44, 0.1));
      expect(qiblaBearingDegrees(24.0889, 32.8998), closeTo(111.29, 0.1));
      expect(distanceToKaabaKm(24.0889, 32.8998), closeTo(769.5, 2));
    });

    test('مدن عالمية: لندن وجاكرتا ونيويورك', () {
      expect(qiblaBearingDegrees(51.5074, -0.1278), closeTo(118.99, 0.1));
      expect(qiblaBearingDegrees(-6.2088, 106.8456), closeTo(295.15, 0.1));
      expect(qiblaBearingDegrees(40.7128, -74.0060), closeTo(58.48, 0.1));
    });

    test('المسافة عند الكعبة نفسها صفر', () {
      expect(distanceToKaabaKm(kaabaLatitude, kaabaLongitude), closeTo(0, 0.01));
    });
  });

  group('زوايا وبوصلة', () {
    test('تطبيع وفرق موقّع عبر التفاف الشمال', () {
      expect(normalizeDegrees(-10), 350);
      expect(normalizeDegrees(370), 10);
      expect(signedAngularDifference(350, 10), 20);
      expect(signedAngularDifference(10, 350), -20);
    });

    test('تنعيم دائري لا يقفز عبر 0/360', () {
      expect(smoothHeading(359, 1, 0.5), closeTo(0, 0.001));
      expect(smoothHeading(10, 20, 0.5), closeTo(15, 0.001));
    });

    test('اتجاه البوصلة مستوياً في الجهات الأربع', () {
      const flat = Vector3(0, 0, 9.8);
      expect(
        compassHeading(
          accelerometer: flat,
          magnetometer: const Vector3(0, 30, -35),
        ).headingDegrees,
        closeTo(0, 0.1),
      );
      expect(
        compassHeading(
          accelerometer: flat,
          magnetometer: const Vector3(-30, 0, -35),
        ).headingDegrees,
        closeTo(90, 0.1),
      );
      expect(
        compassHeading(
          accelerometer: flat,
          magnetometer: const Vector3(0, -30, -35),
        ).headingDegrees,
        closeTo(180, 0.1),
      );
      expect(
        compassHeading(
          accelerometer: flat,
          magnetometer: const Vector3(30, 0, -35),
        ).headingDegrees,
        closeTo(270, 0.1),
      );
    });

    test('مجال شاذ يُكتشف وميل كبير يُكتشف', () {
      final weak = compassHeading(
        accelerometer: const Vector3(0, 0, 9.8),
        magnetometer: const Vector3(0, 5, -5),
      );
      expect(weak.fieldLooksNormal, isFalse);
      final tilted = compassHeading(
        accelerometer: const Vector3(0, 9.8, 0),
        magnetometer: const Vector3(0, 30, -35),
      );
      expect(tilted.tiltTooLarge, isTrue);
    });
  });

  group('السبحة', () {
    test('العدّ وإكمال الهدف مرة واحدة عند بلوغه بالضبط', () {
      var session = const TasbeehSession(
        id: 'x',
        dhikrText: 'سبحان الله',
        goal: 3,
      );
      var result = incrementSession(session);
      expect(result.justReachedGoal, isFalse);
      session = result.session;
      session = incrementSession(session).session;
      result = incrementSession(session);
      expect(result.justReachedGoal, isTrue);
      expect(result.session.completedRounds, 1);
      expect(result.session.totalCount, 3);
      // تجاوز الهدف لا يكرر إكمال الجولة.
      result = incrementSession(result.session);
      expect(result.justReachedGoal, isFalse);
      expect(result.session.completedRounds, 1);
      expect(result.session.count, 4);
      expect(result.session.progress, 1);
      expect(result.session.remaining, 0);
    });

    test('حفظ واسترجاع الجلسة JSON', () {
      const session = TasbeehSession(
        id: 'custom_1',
        dhikrText: 'ذكر مخصص',
        count: 17,
        goal: 500,
        totalCount: 1017,
        completedRounds: 2,
      );
      final restored = TasbeehSession.fromJson(session.toJson());
      expect(restored.id, 'custom_1');
      expect(restored.dhikrText, 'ذكر مخصص');
      expect(restored.count, 17);
      expect(restored.goal, 500);
      expect(restored.totalCount, 1017);
      expect(restored.completedRounds, 2);
    });

    test('سجل يومي وأسبوعي وتقليم', () {
      final now = DateTime(2026, 12, 16, 10);
      var log = <String, int>{};
      log = addToDailyLog(log, now, by: 33);
      log = addToDailyLog(log, now.subtract(const Duration(days: 1)), by: 100);
      log = addToDailyLog(log, now.subtract(const Duration(days: 6)), by: 7);
      log = addToDailyLog(log, now.subtract(const Duration(days: 7)), by: 1000);
      expect(todayTotal(log, now), 33);
      expect(last7DaysTotal(log, now), 140);
      expect(last7Days(log, now).length, 7);
      expect(last7Days(log, now).first.total, 33);
      final pruned = pruneDailyLog(
        {...log, '2020-01-01': 5},
        now,
      );
      expect(pruned.containsKey('2020-01-01'), isFalse);
      expect(pruned.length, log.length);
    });
  });
}
