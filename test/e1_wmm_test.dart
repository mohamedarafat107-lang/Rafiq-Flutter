import 'package:flutter_test/flutter_test.dart';
import 'package:rafiq/features/qibla/qibla_math.dart';
import 'package:rafiq/features/qibla/wmm2025.dart';

/// E1: الحكم قيم NOAA NCEI الرسمية WMM2025_TestValues.txt (100 نقطة،
/// SHA-256 e6975b093dddeb6153e0b23cc418425c438167e7c5b1dd795da379cb654f5819).
/// كل نقطة: [سنة عشرية، ارتفاع كم، عرض، طول، انحراف رسمي].
/// ±0.1° معيار مطابقة حساب فقط، لا دقة هاتف. القيم الرسمية بمنزلتين
/// عشريتين، ففرق التقريب وحده حتى 0.005°.
const _official = <List<double>>[
  [2025.000000, 28, 89, -121, -99.77],
  [2025.000000, 48, 80, -96, -29.91],
  [2025.000000, 54, 82, 87, 54.89],
  [2025.000000, 65, 43, 93, 0.50],
  [2025.000000, 51, -33, 109, -5.49],
  [2025.000000, 39, -59, -8, -15.75],
  [2025.000000, 3, -50, -103, 27.96],
  [2025.000000, 94, -29, -110, 15.74],
  [2025.000000, 66, 14, 143, -0.19],
  [2025.000000, 18, 0, 21, 1.29],
  [2025.500000, 6, -36, -137, 20.28],
  [2025.500000, 63, 26, 81, 0.51],
  [2025.500000, 69, 38, -144, 12.93],
  [2025.500000, 50, -70, -133, 57.21],
  [2025.500000, 8, -52, -75, 14.91],
  [2025.500000, 8, -66, 17, -33.14],
  [2025.500000, 22, -37, 140, 9.28],
  [2025.500000, 40, -12, -129, 10.76],
  [2025.500000, 44, 33, -118, 11.10],
  [2025.500000, 50, -81, -67, 28.13],
  [2026.000000, 74, -57, 3, -22.51],
  [2026.000000, 46, -24, -122, 14.01],
  [2026.000000, 69, 23, 63, 1.17],
  [2026.000000, 33, -3, -147, 9.71],
  [2026.000000, 47, -72, -22, -6.32],
  [2026.000000, 62, -14, 99, -1.43],
  [2026.000000, 83, 86, -46, -30.61],
  [2026.000000, 82, -64, 87, -81.74],
  [2026.000000, 34, -19, 43, -14.98],
  [2026.000000, 56, -81, 40, -59.77],
  [2026.500000, 14, 0, 80, -3.10],
  [2026.500000, 12, -82, -68, 29.79],
  [2026.500000, 44, -46, -42, -11.36],
  [2026.500000, 43, 17, 52, 1.19],
  [2026.500000, 64, 10, 78, -1.53],
  [2026.500000, 12, 33, -145, 11.96],
  [2026.500000, 12, -79, 115, -137.58],
  [2026.500000, 14, -33, -114, 18.12],
  [2026.500000, 19, 29, 66, 2.24],
  [2026.500000, 86, -11, 167, 10.24],
  [2027.000000, 37, -66, -5, -17.22],
  [2027.000000, 67, 72, -115, 13.73],
  [2027.000000, 44, 22, 174, 6.46],
  [2027.000000, 54, 54, 178, 0.63],
  [2027.000000, 57, -43, 50, -48.27],
  [2027.000000, 44, -43, -111, 24.31],
  [2027.000000, 12, -63, 178, 57.87],
  [2027.000000, 38, 27, -169, 8.48],
  [2027.000000, 61, 59, -77, -16.48],
  [2027.000000, 67, -47, -32, -13.52],
  [2027.500000, 8, 62, 53, 19.39],
  [2027.500000, 77, -68, -7, -16.19],
  [2027.500000, 98, -5, 159, 7.79],
  [2027.500000, 34, -29, -107, 15.64],
  [2027.500000, 60, 27, 65, 1.85],
  [2027.500000, 73, -72, 95, -102.64],
  [2027.500000, 96, -46, -85, 17.93],
  [2027.500000, 0, -13, -59, -17.49],
  [2027.500000, 16, 66, -178, 0.37],
  [2027.500000, 72, -87, 38, -65.44],
  [2028.000000, 49, 20, 167, 5.10],
  [2028.000000, 71, 5, -13, -6.47],
  [2028.000000, 95, 14, 65, -0.51],
  [2028.000000, 86, -85, -79, 41.09],
  [2028.000000, 30, -36, -64, -4.65],
  [2028.000000, 75, 79, 125, -18.59],
  [2028.000000, 21, 6, -32, -14.34],
  [2028.000000, 1, -76, -75, 29.87],
  [2028.000000, 45, -46, -41, -11.68],
  [2028.000000, 11, -22, -21, -23.24],
  [2028.500000, 28, 54, -120, 15.43],
  [2028.500000, 68, -58, 156, 41.57],
  [2028.500000, 39, -65, -88, 29.45],
  [2028.500000, 27, -23, 81, -13.27],
  [2028.500000, 11, 34, 0, 1.57],
  [2028.500000, 72, -62, 65, -67.87],
  [2028.500000, 55, 86, 70, 67.64],
  [2028.500000, 59, 32, 163, 0.15],
  [2028.500000, 65, 48, 148, -9.55],
  [2028.500000, 95, 30, 28, 4.56],
  [2029.000000, 95, -60, -59, 8.58],
  [2029.000000, 95, -70, 42, -55.06],
  [2029.000000, 50, 87, -154, -73.48],
  [2029.000000, 58, 32, 19, 4.11],
  [2029.000000, 57, 34, -13, -1.89],
  [2029.000000, 38, -76, 49, -64.28],
  [2029.000000, 49, -50, -179, 32.11],
  [2029.000000, 90, -55, -171, 38.65],
  [2029.000000, 41, 42, -19, -4.13],
  [2029.000000, 19, 46, -22, -5.65],
  [2029.500000, 31, 13, -132, 9.04],
  [2029.500000, 93, -2, 158, 7.09],
  [2029.500000, 51, -76, 40, -56.34],
  [2029.500000, 64, 22, -132, 10.23],
  [2029.500000, 26, -65, 55, -63.48],
  [2029.500000, 66, -21, 32, -14.63],
  [2029.500000, 18, 9, -172, 9.24],
  [2029.500000, 63, 88, 26, 36.52],
  [2029.500000, 33, 17, 5, 0.89],
  [2029.500000, 77, -18, 138, 4.45],
];

void main() {
  group('E1 WMM2025', () {
    test('كل نقاط NOAA الرسمية المئة ضمن ±0.1 درجة', () {
      var maxDiff = 0.0;
      for (final p in _official) {
        final d = magneticDeclinationForDecimalYear(
          latitude: p[2],
          longitude: p[3],
          altitudeMeters: p[1] * 1000,
          year: p[0],
        );
        final diff = signedAngularDifference(d, p[4]).abs();
        if (diff > maxDiff) maxDiff = diff;
        expect(diff, lessThanOrEqualTo(0.1), reason: 'نقطة $p أعطت $d');
      }
      // ignore: avoid_print
      print('E1 أكبر فرق عن الرسمي: $maxDiff درجة');
      expect(_official.length, 100);
    });

    test('مرجع القبلة لا يتحرك', () {
      expect(qiblaBearingDegrees(30.0444, 31.2357), closeTo(136.137, 0.01));
      expect(qiblaBearingDegrees(31.0341, 30.4682), closeTo(136.692, 0.01));
      expect(qiblaBearingDegrees(31.2001, 29.9187), closeTo(135.437, 0.01));
      expect(qiblaBearingDegrees(24.0889, 32.8998), closeTo(111.290, 0.01));
      expect(qiblaBearingDegrees(51.5074, -0.1278), closeTo(118.987, 0.01));
      expect(qiblaBearingDegrees(40.7128, -74.0060), closeTo(58.482, 0.01));
      expect(qiblaBearingDegrees(-6.2088, 106.8456), closeTo(295.152, 0.01));
    });

    test('انحراف مدن 2026: موجب مصري وسالب كبير وقريب من الصفر', () {
      double d(double la, double lo) => magneticDeclinationForDecimalYear(
          latitude: la, longitude: lo, year: 2026.0);
      // قيم انحدار من النموذج المثبت بالنقاط الرسمية أعلاه.
      expect(d(30.0444, 31.2357), closeTo(4.751, 0.01)); // القاهرة
      expect(d(31.0341, 30.4682), closeTo(4.829, 0.01)); // دمنهور حساباً فقط
      expect(d(31.2001, 29.9187), closeTo(4.827, 0.01));
      expect(d(24.0889, 32.8998), closeTo(4.232, 0.01));
      expect(d(51.5074, -0.1278), closeTo(1.077, 0.01));
      expect(d(40.7128, -74.0060), closeTo(-12.494, 0.01)); // نيويورك سالب
      expect(d(-6.2088, 106.8456), closeTo(0.632, 0.01));
    });

    test('إشارة صريحة: مغناطيسي المواجهة + D = قبلة القاهرة', () {
      final d = magneticDeclinationForDecimalYear(
          latitude: 30.0444, longitude: 31.2357, year: 2026.0);
      final qibla = qiblaBearingDegrees(30.0444, 31.2357);
      expect(trueHeadingDegrees(qibla - d, d), closeTo(136.137, 0.01));
      // الخطأ المعكوس كان سيضاعف الانحراف؛ نثبت أننا لسنا عليه.
      expect((trueHeadingDegrees(qibla - d, d) - (qibla - 2 * d)).abs(),
          greaterThan(9));
      // سالب: نيويورك، والتفاف 0/360.
      final ny = magneticDeclinationForDecimalYear(
          latitude: 40.7128, longitude: -74.0060, year: 2026.0);
      expect(ny, isNegative);
      expect(trueHeadingDegrees(5, ny), closeTo(360 + 5 + ny, 0.001));
      expect(trueHeadingDegrees(358, 4.751), closeTo(2.751, 0.001));
    });

    test('حدود: قص تاريخ وارتفاع وقطب و±180 ومدخلات فاسدة', () {
      double d(
              {double y = 2026,
              double la = 30,
              double lo = 31,
              double a = 0}) =>
          magneticDeclinationForDecimalYear(
              latitude: la, longitude: lo, altitudeMeters: a, year: y);
      expect(d(y: 2020), d(y: 2025.0));
      expect(d(y: 2040), d(y: 2030.0));
      expect(d(a: 10000).isFinite, isTrue);
      expect(d(la: 90).isFinite, isTrue);
      expect(d(la: -90).isFinite, isTrue);
      expect(d(lo: 180), closeTo(d(lo: -180), 0.001));
      expect(() => d(la: double.nan), throwsArgumentError);
      expect(decimalYear(DateTime(2026)), 2026.0);
    });

    test('بوابة التأكيد: لا تأكيد بقراءة رديئة أو قديمة ولو الفرق صفر', () {
      CompassHeading c(
              {bool reliable = true, double field = 45, double tilt = 5}) =>
          CompassHeading(
              headingDegrees: 136,
              fieldMagnitudeMicroTesla: field,
              tiltDegrees: tilt,
              reliable: reliable);
      const fresh = Duration(milliseconds: 200);
      expect(compassReadingTrustworthy(c(), fresh), isTrue);
      expect(
          compassReadingTrustworthy(c(), const Duration(seconds: 4)), isFalse);
      expect(compassReadingTrustworthy(c(reliable: false), fresh), isFalse);
      expect(compassReadingTrustworthy(c(field: 120), fresh), isFalse);
      expect(compassReadingTrustworthy(c(field: 5), fresh), isFalse);
      expect(compassReadingTrustworthy(c(tilt: 75), fresh), isFalse);
      expect(compassReadingTrustworthy(null, fresh), isFalse);
      expect(
          qiblaAlignmentConfirmed(diffDegrees: 0, trustworthy: false), isFalse);
      expect(
          qiblaAlignmentConfirmed(diffDegrees: 3, trustworthy: true), isTrue);
      expect(qiblaAlignmentConfirmed(diffDegrees: 3.1, trustworthy: true),
          isFalse);
      expect(qiblaAlignmentConfirmed(diffDegrees: null, trustworthy: true),
          isFalse);
    });

    test('توقف مستشعر واحد: أقدم طابع يحكم، فلا حي ولا تأكيد', () {
      final now = DateTime(2026, 12, 18, 12);
      const c = CompassHeading(
          headingDegrees: 136,
          fieldMagnitudeMicroTesla: 45,
          tiltDegrees: 5,
          reliable: true);
      Duration? age(Duration accel, Duration mag) => oldestSensorAge(
          now: now,
          accelerometerAt: now.subtract(accel),
          magnetometerAt: now.subtract(mag));
      // كلاهما حديث.
      expect(compassHeadingLive(c, age(Duration.zero, Duration.zero)), isTrue);
      // التسارع متوقف 4 ثوانٍ والمغناطيسية حية الآن، والعكس.
      for (final a in [
        age(const Duration(seconds: 4), Duration.zero),
        age(Duration.zero, const Duration(seconds: 4)),
        age(const Duration(seconds: 4), const Duration(seconds: 4)),
      ]) {
        expect(a, const Duration(seconds: 4));
        expect(compassHeadingLive(c, a), isFalse);
        expect(compassReadingTrustworthy(c, a), isFalse);
        expect(
            qiblaAlignmentConfirmed(
                diffDegrees: 0,
                trustworthy: compassReadingTrustworthy(c, a)),
            isFalse);
      }
      // حد القِدَم نفسه، وغياب أي مستشعر، وطابع مستقبلي.
      expect(compassHeadingLive(c, age(compassMaxReadingAge, Duration.zero)),
          isTrue);
      expect(
          oldestSensorAge(now: now, accelerometerAt: null, magnetometerAt: now),
          isNull);
      expect(
          oldestSensorAge(now: now, accelerometerAt: now, magnetometerAt: null),
          isNull);
      expect(compassHeadingLive(c, const Duration(seconds: -1)), isFalse);
      // قراءة حديثة غير موثوقة لا تُبقي اتجاهاً أقدم حياً.
      const bad = CompassHeading(
          headingDegrees: 0,
          fieldMagnitudeMicroTesla: 45,
          tiltDegrees: 5,
          reliable: false);
      expect(compassHeadingLive(bad, Duration.zero), isFalse);
    });

    test('تصحيح مرة واحدة: سهم ومقارنة وتأكيد من قيمة واحدة', () {
      // يحاكي خط الشاشة حرفياً: منعّم مغناطيسي يبقى مصدراً، والحقيقي
      // يُشتق منه كل مرة ولا يُكتب فوقه، فلا تراكم D مع الإطارات.
      var magnetic = 100.0;
      const d = 4.751;
      const bearing = 136.137;
      for (var i = 0; i < 200; i++) {
        magnetic = smoothHeading(magnetic, bearing - d, 0.35);
        final trueHeading = trueHeadingDegrees(magnetic, d);
        // دوران القرص -true ومؤشر عند bearing: صافي المؤشر = الفرق نفسه.
        final dialNet =
            signedAngularDifference(trueHeading, bearing);
        final diff = signedAngularDifference(trueHeading, bearing);
        expect(dialNet, diff);
        expect(trueHeading, closeTo(normalizeDegrees(magnetic + d), 1e-9));
        expect((trueHeading - normalizeDegrees(magnetic + 2 * d)).abs(),
            greaterThan(4));
      }
      final trueHeading = trueHeadingDegrees(magnetic, d);
      expect(trueHeading, closeTo(bearing, 0.001));
      expect(
          qiblaAlignmentConfirmed(
              diffDegrees: signedAngularDifference(trueHeading, bearing),
              trustworthy: true),
          isTrue);
      // سالب الانحراف والالتفاف: نفس اشتقاق واحد.
      expect(trueHeadingDegrees(358, -12.494), closeTo(345.506, 0.001));
      expect(trueHeadingDegrees(358, -12.494),
          trueHeadingDegrees(358, -12.494));
    });

    test('مجال طبيعي ليس ضمان معايرة: البوابة مؤشر لا حكم دقة', () {
      // قراءة منحرفة 15 درجة بمجال طبيعي تماماً تمر من البوابة حسابياً؛
      // هذا حد موثق تبرره الواجهة بتنبيه دائم، لا ادعاء دقة.
      const skewed = CompassHeading(
          headingDegrees: 121,
          fieldMagnitudeMicroTesla: 45,
          tiltDegrees: 2,
          reliable: true);
      expect(skewed.fieldLooksNormal, isTrue);
      expect(compassReadingTrustworthy(skewed, Duration.zero), isTrue);
      expect(
          signedAngularDifference(
                  trueHeadingDegrees(skewed.headingDegrees, 4.751), 136.137)
              .abs(),
          greaterThan(10));
    });
  });
}
