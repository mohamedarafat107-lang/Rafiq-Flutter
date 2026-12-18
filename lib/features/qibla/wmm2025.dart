import 'dart:math' as math;

/// الانحراف المغناطيسي بنموذج WMM2025 الرسمي — حساب Dart نقي، أوفلاين
/// بالكامل، بلا مكتبات ولا قناة أصلية ولا إنترنت (E1).
///
/// المصدر: NOAA NCEI وBGS، الحزمة الرسمية
/// https://www.ncei.noaa.gov/sites/default/files/2024-12/WMM2025COF.zip
/// (نُزّلت 18 ديسمبر 2026 من ncei.noaa.gov فقط).
/// - ترويسة الملف: `2025.0 WMM-2025 11/13/2024`، 90 سطر معاملات، درجة 12.
/// - SHA-256 لملف WMM2025.COF:
///   dfa8597825af4e0b87ff4198a5b4fb661b3c49f4cd090cd0164e0259b075582f
/// - SHA-256 للحزمة WMM2025COF.zip:
///   2e76569370d081f2cd7919490218bd094ca9afde347b198eff5621e0af460d03
/// - الترخيص: عمل حكومة أمريكية، ملكية عامة في الولايات المتحدة.
/// - DOI البيانات 10.25921/aqfd-sd83. الصلاحية 2025-01-01 إلى 2029-12-31؛
///   تاريخ خارج 2025.0–2030.0 يُقصّ للحد (لا استقراء صامت)، وتحديث
///   WMM2030 مهمة مستقبلية مسجلة.
///
/// المعاملات أدناه مولّدة آلياً من الملف الرسمي، لا منسوخة يدوياً.
/// المعادلات من التقرير الفني الرسمي: جيوديسي WGS84 ← مركزي، توافقيات
/// كروية Schmidt شبه مطبّعة، تغيّر علماني خطي من 2025.0،
/// `D = atan2(Y, X)` موجب شرقاً. الحكم قيم NOAA الرسمية في
/// test/e1_wmm_test.dart (±0.1° معيار مطابقة حساب فقط، لا دقة هاتف).

class _C {
  const _C(this.n, this.m, this.g, this.h, this.gDot, this.hDot);
  final int n;
  final int m;
  final double g;
  final double h;
  final double gDot;
  final double hDot;
}

const List<_C> _coeffs = [
  _C(1, 0, -29351.8, 0.0, 12.0, 0.0),
  _C(1, 1, -1410.8, 4545.4, 9.7, -21.5),
  _C(2, 0, -2556.6, 0.0, -11.6, 0.0),
  _C(2, 1, 2951.1, -3133.6, -5.2, -27.7),
  _C(2, 2, 1649.3, -815.1, -8.0, -12.1),
  _C(3, 0, 1361.0, 0.0, -1.3, 0.0),
  _C(3, 1, -2404.1, -56.6, -4.2, 4.0),
  _C(3, 2, 1243.8, 237.5, 0.4, -0.3),
  _C(3, 3, 453.6, -549.5, -15.6, -4.1),
  _C(4, 0, 895.0, 0.0, -1.6, 0.0),
  _C(4, 1, 799.5, 278.6, -2.4, -1.1),
  _C(4, 2, 55.7, -133.9, -6.0, 4.1),
  _C(4, 3, -281.1, 212.0, 5.6, 1.6),
  _C(4, 4, 12.1, -375.6, -7.0, -4.4),
  _C(5, 0, -233.2, 0.0, 0.6, 0.0),
  _C(5, 1, 368.9, 45.4, 1.4, -0.5),
  _C(5, 2, 187.2, 220.2, 0.0, 2.2),
  _C(5, 3, -138.7, -122.9, 0.6, 0.4),
  _C(5, 4, -142.0, 43.0, 2.2, 1.7),
  _C(5, 5, 20.9, 106.1, 0.9, 1.9),
  _C(6, 0, 64.4, 0.0, -0.2, 0.0),
  _C(6, 1, 63.8, -18.4, -0.4, 0.3),
  _C(6, 2, 76.9, 16.8, 0.9, -1.6),
  _C(6, 3, -115.7, 48.8, 1.2, -0.4),
  _C(6, 4, -40.9, -59.8, -0.9, 0.9),
  _C(6, 5, 14.9, 10.9, 0.3, 0.7),
  _C(6, 6, -60.7, 72.7, 0.9, 0.9),
  _C(7, 0, 79.5, 0.0, -0.0, 0.0),
  _C(7, 1, -77.0, -48.9, -0.1, 0.6),
  _C(7, 2, -8.8, -14.4, -0.1, 0.5),
  _C(7, 3, 59.3, -1.0, 0.5, -0.8),
  _C(7, 4, 15.8, 23.4, -0.1, 0.0),
  _C(7, 5, 2.5, -7.4, -0.8, -1.0),
  _C(7, 6, -11.1, -25.1, -0.8, 0.6),
  _C(7, 7, 14.2, -2.3, 0.8, -0.2),
  _C(8, 0, 23.2, 0.0, -0.1, 0.0),
  _C(8, 1, 10.8, 7.1, 0.2, -0.2),
  _C(8, 2, -17.5, -12.6, 0.0, 0.5),
  _C(8, 3, 2.0, 11.4, 0.5, -0.4),
  _C(8, 4, -21.7, -9.7, -0.1, 0.4),
  _C(8, 5, 16.9, 12.7, 0.3, -0.5),
  _C(8, 6, 15.0, 0.7, 0.2, -0.6),
  _C(8, 7, -16.8, -5.2, -0.0, 0.3),
  _C(8, 8, 0.9, 3.9, 0.2, 0.2),
  _C(9, 0, 4.6, 0.0, -0.0, 0.0),
  _C(9, 1, 7.8, -24.8, -0.1, -0.3),
  _C(9, 2, 3.0, 12.2, 0.1, 0.3),
  _C(9, 3, -0.2, 8.3, 0.3, -0.3),
  _C(9, 4, -2.5, -3.3, -0.3, 0.3),
  _C(9, 5, -13.1, -5.2, 0.0, 0.2),
  _C(9, 6, 2.4, 7.2, 0.3, -0.1),
  _C(9, 7, 8.6, -0.6, -0.1, -0.2),
  _C(9, 8, -8.7, 0.8, 0.1, 0.4),
  _C(9, 9, -12.9, 10.0, -0.1, 0.1),
  _C(10, 0, -1.3, 0.0, 0.1, 0.0),
  _C(10, 1, -6.4, 3.3, 0.0, 0.0),
  _C(10, 2, 0.2, 0.0, 0.1, -0.0),
  _C(10, 3, 2.0, 2.4, 0.1, -0.2),
  _C(10, 4, -1.0, 5.3, -0.0, 0.1),
  _C(10, 5, -0.6, -9.1, -0.3, -0.1),
  _C(10, 6, -0.9, 0.4, 0.0, 0.1),
  _C(10, 7, 1.5, -4.2, -0.1, 0.0),
  _C(10, 8, 0.9, -3.8, -0.1, -0.1),
  _C(10, 9, -2.7, 0.9, -0.0, 0.2),
  _C(10, 10, -3.9, -9.1, -0.0, -0.0),
  _C(11, 0, 2.9, 0.0, 0.0, 0.0),
  _C(11, 1, -1.5, 0.0, -0.0, -0.0),
  _C(11, 2, -2.5, 2.9, 0.0, 0.1),
  _C(11, 3, 2.4, -0.6, 0.0, -0.0),
  _C(11, 4, -0.6, 0.2, 0.0, 0.1),
  _C(11, 5, -0.1, 0.5, -0.1, -0.0),
  _C(11, 6, -0.6, -0.3, 0.0, -0.0),
  _C(11, 7, -0.1, -1.2, -0.0, 0.1),
  _C(11, 8, 1.1, -1.7, -0.1, -0.0),
  _C(11, 9, -1.0, -2.9, -0.1, 0.0),
  _C(11, 10, -0.2, -1.8, -0.1, 0.0),
  _C(11, 11, 2.6, -2.3, -0.1, 0.0),
  _C(12, 0, -2.0, 0.0, 0.0, 0.0),
  _C(12, 1, -0.2, -1.3, 0.0, -0.0),
  _C(12, 2, 0.3, 0.7, -0.0, 0.0),
  _C(12, 3, 1.2, 1.0, -0.0, -0.1),
  _C(12, 4, -1.3, -1.4, -0.0, 0.1),
  _C(12, 5, 0.6, -0.0, -0.0, -0.0),
  _C(12, 6, 0.6, 0.6, 0.1, -0.0),
  _C(12, 7, 0.5, -0.1, -0.0, -0.0),
  _C(12, 8, -0.1, 0.8, 0.0, 0.0),
  _C(12, 9, -0.4, 0.1, 0.0, -0.0),
  _C(12, 10, -0.2, -1.0, -0.1, -0.0),
  _C(12, 11, -1.3, 0.1, -0.0, 0.0),
  _C(12, 12, -0.7, 0.2, -0.1, -0.1),
];

/// سنة عشرية لتاريخ (بداية السنة = .0).
double decimalYear(DateTime date) {
  final start = DateTime(date.year);
  final next = DateTime(date.year + 1);
  return date.year +
      date.difference(start).inMicroseconds /
          next.difference(start).inMicroseconds;
}

/// الانحراف المغناطيسي بالدرجات، موجب شرقاً: الحقيقي = المغناطيسي + D.
double magneticDeclinationDegrees({
  required double latitude,
  required double longitude,
  double altitudeMeters = 0,
  required DateTime date,
}) =>
    magneticDeclinationForDecimalYear(
      latitude: latitude,
      longitude: longitude,
      altitudeMeters: altitudeMeters,
      year: decimalYear(date),
    );

double magneticDeclinationForDecimalYear({
  required double latitude,
  required double longitude,
  double altitudeMeters = 0,
  required double year,
}) {
  if (!latitude.isFinite || !longitude.isFinite || !year.isFinite) {
    throw ArgumentError('WMM2025: مدخلات غير صالحة');
  }
  // قصّ مُفصح: صلاحية النموذج، وارتفاع معقول، وقطب رياضي بلا انهيار.
  final t = year.clamp(2025.0, 2030.0) - 2025.0;
  final alt =
      altitudeMeters.isFinite ? altitudeMeters.clamp(-1000.0, 100000.0) : 0.0;
  final lat = latitude.clamp(-89.9999, 89.9999);
  var lon = longitude % 360.0;
  if (lon > 180.0) lon -= 360.0;
  if (lon < -180.0) lon += 360.0;

  final phi = lat * math.pi / 180.0;
  final lambda = lon * math.pi / 180.0;
  // WGS84: جيوديسي إلى مركزي.
  const a = 6378137.0;
  const f = 1.0 / 298.257223563;
  const e2 = f * (2 - f);
  final sinPhi = math.sin(phi);
  final rc = a / math.sqrt(1 - e2 * sinPhi * sinPhi);
  final p = (rc + alt) * math.cos(phi);
  final z = (rc * (1 - e2) + alt) * sinPhi;
  final r = math.sqrt(p * p + z * z);
  final phiP = math.asin(z / r);
  final sp = math.sin(phiP);
  final cp = math.cos(phiP);

  // ليجندر مصاحبة (بلا إشارة كوندون-شورتلي) ومشتقتها بالنسبة لعرض
  // مركزي، ثم عامل Schmidt شبه المطبّع. درجة 12 فقط، فلا فيض عددي.
  final leg = List.generate(13, (_) => List.filled(13, 0.0));
  final dLeg = List.generate(13, (_) => List.filled(13, 0.0));
  double factorial(int n) {
    var v = 1.0;
    for (var i = 2; i <= n; i++) {
      v *= i;
    }
    return v;
  }

  for (var m = 0; m <= 12; m++) {
    var doubleFact = 1.0;
    for (var k = 1; k < 2 * m; k += 2) {
      doubleFact *= k;
    }
    leg[m][m] = doubleFact * math.pow(cp, m).toDouble();
    dLeg[m][m] =
        m == 0 ? 0 : -doubleFact * m * math.pow(cp, m - 1).toDouble() * sp;
    if (m < 12) {
      leg[m + 1][m] = sp * (2 * m + 1) * leg[m][m];
      dLeg[m + 1][m] = (2 * m + 1) * (cp * leg[m][m] + sp * dLeg[m][m]);
    }
    for (var n = m + 2; n <= 12; n++) {
      leg[n][m] =
          ((2 * n - 1) * sp * leg[n - 1][m] - (n + m - 1) * leg[n - 2][m]) /
              (n - m);
      dLeg[n][m] = ((2 * n - 1) * (cp * leg[n - 1][m] + sp * dLeg[n - 1][m]) -
              (n + m - 1) * dLeg[n - 2][m]) /
          (n - m);
    }
  }
  for (var n = 0; n <= 12; n++) {
    for (var m = 1; m <= n; m++) {
      final factor = math.sqrt(2 * factorial(n - m) / factorial(n + m));
      leg[n][m] *= factor;
      dLeg[n][m] *= factor;
    }
  }

  const aRef = 6371200.0; // نصف قطر الإسناد الجيومغناطيسي
  var xP = 0.0, y = 0.0, zP = 0.0;
  for (final c in _coeffs) {
    final g = c.g + t * c.gDot;
    final h = c.h + t * c.hDot;
    final ar = math.pow(aRef / r, c.n + 2).toDouble();
    final cosM = math.cos(c.m * lambda);
    final sinM = math.sin(c.m * lambda);
    final gh = g * cosM + h * sinM;
    xP -= ar * gh * dLeg[c.n][c.m];
    y += ar * c.m * (g * sinM - h * cosM) * leg[c.n][c.m] / cp;
    zP -= ar * (c.n + 1) * gh * leg[c.n][c.m];
  }
  // تدوير المركزي إلى الجيوديسي (إشارته مثبتة بقيم X/Y/Z الرسمية).
  final psi = phi - phiP;
  final x = xP * math.cos(psi) + zP * math.sin(psi);
  return math.atan2(y, x) * 180.0 / math.pi;
}
