import 'dart:math' as math;

/// حسابات القبلة والبوصلة — دوال نقية بلا Flutter ولا حساسات،
/// حتى تُختبر وحدها (انظر test/phase5_logic_test.dart).
///
/// اتجاه القبلة: الاتجاه الابتدائي (initial bearing) على الكرة
/// من موقع المستخدم إلى الكعبة، بالدرجات من الشمال الحقيقي
/// باتجاه عقارب الساعة (0 = شمال، 90 = شرق).
/// المسافة: هافرساين بنصف قطر أرض متوسط 6371 كم (تقريبية).

/// إحداثيات الكعبة المشرفة.
const double kaabaLatitude = 21.4225;
const double kaabaLongitude = 39.8262;

const double _earthRadiusKm = 6371.0;

double _toRadians(double degrees) => degrees * math.pi / 180.0;
double _toDegrees(double radians) => radians * 180.0 / math.pi;

/// تطبيع أي زاوية إلى المجال [0, 360).
double normalizeDegrees(double degrees) {
  final result = degrees % 360.0;
  return result < 0 ? result + 360.0 : result;
}

/// اتجاه القبلة بالدرجات من الشمال الحقيقي لموقع (latitude, longitude).
double qiblaBearingDegrees(double latitude, double longitude) {
  final phi1 = _toRadians(latitude);
  final phi2 = _toRadians(kaabaLatitude);
  final deltaLambda = _toRadians(kaabaLongitude - longitude);
  final y = math.sin(deltaLambda) * math.cos(phi2);
  final x = math.cos(phi1) * math.sin(phi2) -
      math.sin(phi1) * math.cos(phi2) * math.cos(deltaLambda);
  return normalizeDegrees(_toDegrees(math.atan2(y, x)));
}

/// المسافة التقريبية إلى الكعبة بالكيلومتر (هافرساين).
double distanceToKaabaKm(double latitude, double longitude) {
  final phi1 = _toRadians(latitude);
  final phi2 = _toRadians(kaabaLatitude);
  final deltaPhi = _toRadians(kaabaLatitude - latitude);
  final deltaLambda = _toRadians(kaabaLongitude - longitude);
  final a = math.sin(deltaPhi / 2) * math.sin(deltaPhi / 2) +
      math.cos(phi1) *
          math.cos(phi2) *
          math.sin(deltaLambda / 2) *
          math.sin(deltaLambda / 2);
  // حماية من تجاوز 1 بسبب التقريب عند النقاط المتقابلة.
  final clamped = a.clamp(0.0, 1.0);
  return 2 * _earthRadiusKm * math.asin(math.sqrt(clamped));
}

/// أصغر فرق زاوي موقّع من [fromDegrees] إلى [toDegrees] في (-180, 180].
/// موجب يعني الهدف يمين الاتجاه الحالي (باتجاه عقارب الساعة).
double signedAngularDifference(double fromDegrees, double toDegrees) {
  var diff = normalizeDegrees(toDegrees - fromDegrees);
  if (diff > 180.0) diff -= 360.0;
  return diff;
}

/// متجه ثلاثي بسيط لقراءات الحساسات (x يمين، y أعلى الهاتف، z خارج الشاشة).
class Vector3 {
  const Vector3(this.x, this.y, this.z);

  final double x;
  final double y;
  final double z;

  double get length => math.sqrt(x * x + y * y + z * z);

  Vector3 normalized() {
    final len = length;
    if (len == 0) return const Vector3(0, 0, 0);
    return Vector3(x / len, y / len, z / len);
  }

  Vector3 cross(Vector3 other) => Vector3(
        y * other.z - z * other.y,
        z * other.x - x * other.z,
        x * other.y - y * other.x,
      );

  /// مرشح تمرير منخفض: يقرّب القيمة الحالية من قراءة جديدة.
  Vector3 lowPass(Vector3 next, double alpha) => Vector3(
        x + alpha * (next.x - x),
        y + alpha * (next.y - y),
        z + alpha * (next.z - z),
      );
}

/// نتيجة حساب اتجاه البوصلة من قراءتي التسارع والمغناطيسية.
class CompassHeading {
  const CompassHeading({
    required this.headingDegrees,
    required this.fieldMagnitudeMicroTesla,
    required this.tiltDegrees,
    required this.reliable,
  });

  /// اتجاه أعلى الهاتف من الشمال المغناطيسي بالدرجات [0, 360).
  final double headingDegrees;

  /// شدة المجال المغناطيسي المقاسة (ميكروتسلا).
  final double fieldMagnitudeMicroTesla;

  /// ميل الهاتف عن الوضع الأفقي بالدرجات (0 = مستوٍ تماماً).
  final double tiltDegrees;

  /// هل القراءة صالحة هندسياً (مجال وجاذبية غير متوازيين تقريباً).
  final bool reliable;

  /// المجال الأرضي الطبيعي تقريباً 25–65 ميكروتسلا؛ خارج ذلك
  /// غالباً تشويش من معدن/مغناطيس قريب أو معايرة ضعيفة.
  bool get fieldLooksNormal =>
      fieldMagnitudeMicroTesla >= 20 && fieldMagnitudeMicroTesla <= 70;

  /// ميل كبير يجعل الاتجاه أقل ثباتاً حتى مع تعويض الميل.
  bool get tiltTooLarge => tiltDegrees > 60;
}

/// اتجاه البوصلة مع تعويض الميل (tilt compensation) بنفس فكرة
/// SensorManager.getRotationMatrix في أندرويد:
/// شرق = مجال × جاذبية، شمال = جاذبية × شرق،
/// ثم اتجاه محور y (أعلى الهاتف) بالنسبة للشرق والشمال.
CompassHeading compassHeading({
  required Vector3 accelerometer,
  required Vector3 magnetometer,
}) {
  final gravity = accelerometer.normalized();
  final eastRaw = magnetometer.cross(gravity);
  final eastLength = eastRaw.length;
  final field = magnetometer.length;
  // زاوية الميل: محور z خارج الشاشة؛ مستوٍ وجهه لأعلى يعني z ≈ الجاذبية.
  final tilt = _toDegrees(math.acos(gravity.z.clamp(-1.0, 1.0))).abs();
  final tiltFromHorizontal = tilt > 90 ? 180 - tilt : tilt;

  if (eastLength < 0.1 || gravity.length == 0) {
    return CompassHeading(
      headingDegrees: 0,
      fieldMagnitudeMicroTesla: field,
      tiltDegrees: tiltFromHorizontal,
      reliable: false,
    );
  }
  final east = eastRaw.normalized();
  final north = gravity.cross(east);
  final heading = normalizeDegrees(_toDegrees(math.atan2(east.y, north.y)));
  return CompassHeading(
    headingDegrees: heading,
    fieldMagnitudeMicroTesla: field,
    tiltDegrees: tiltFromHorizontal,
    reliable: true,
  );
}

/// تنعيم دائري للاتجاه: يتحرك من [current] نحو [target] بخطوة نسبية
/// مع احترام التفاف 0/360 حتى لا يقفز السهم عبر الشمال.
double smoothHeading(double current, double target, double alpha) {
  final diff = signedAngularDifference(current, target);
  return normalizeDegrees(current + alpha * diff);
}

/// مدينة مصرية للبديل اليدوي عند تعذّر GPS.
/// هذه إحداثيات مدينة تقريبية موسومة بوضوح في الواجهة،
/// ولا تُعرض أبداً على أنها موقع فعلي للمستخدم.
class EgyptianCity {
  const EgyptianCity(this.name, this.latitude, this.longitude);

  final String name;
  final double latitude;
  final double longitude;
}

const List<EgyptianCity> egyptianCities = [
  EgyptianCity('القاهرة', 30.0444, 31.2357),
  EgyptianCity('الجيزة', 30.0131, 31.2089),
  EgyptianCity('الإسكندرية', 31.2001, 29.9187),
  EgyptianCity('المنصورة', 31.0409, 31.3785),
  EgyptianCity('طنطا', 30.7865, 31.0004),
  EgyptianCity('الزقازيق', 30.5877, 31.5020),
  EgyptianCity('الإسماعيلية', 30.5965, 32.2715),
  EgyptianCity('بورسعيد', 31.2653, 32.3019),
  EgyptianCity('السويس', 29.9668, 32.5498),
  EgyptianCity('الفيوم', 29.3084, 30.8428),
  EgyptianCity('بني سويف', 29.0661, 31.0994),
  EgyptianCity('المنيا', 28.1099, 30.7503),
  EgyptianCity('أسيوط', 27.1809, 31.1837),
  EgyptianCity('سوهاج', 26.5570, 31.6948),
  EgyptianCity('قنا', 26.1642, 32.7267),
  EgyptianCity('الأقصر', 25.6872, 32.6396),
  EgyptianCity('أسوان', 24.0889, 32.8998),
  EgyptianCity('الغردقة', 27.2579, 33.8116),
  EgyptianCity('شرم الشيخ', 27.9158, 34.3310),
  EgyptianCity('دمياط', 31.4175, 31.8144),
];

/// E1: تحويل واحد فقط من المغناطيسي إلى الحقيقي.
/// اتفاقية الإشارة: الحقيقي = المغناطيسي + الانحراف (موجب شرقاً).
/// رقم القبلة الأساسي لا يُحرَّك أبداً؛ يُصحَّح اتجاه البوصلة وحده.
double trueHeadingDegrees(double magneticDegrees, double declinationDegrees) =>
    normalizeDegrees(magneticDegrees + declinationDegrees);

/// نافذة تأكيد المواجهة المعتمدة بعد التصحيح.
const double qiblaAlignmentWindowDegrees = 3;

/// أقصى قِدَم لقراءة تُعرض حية؛ بعدها متجمدة ولا تأكيد ولا اتجاه حي.
const Duration compassMaxReadingAge = Duration(seconds: 3);

/// قِدَم القراءة المركبة = قِدَم أقدم مستشعر فيها. اتجاه البوصلة
/// يحتاج التسارع والمغناطيسية معاً، فتوقف أيٍّ منهما وحده يجعل
/// القراءة قديمة مهما استمر الآخر. غياب أي طابع = لا قراءة.
Duration? oldestSensorAge({
  required DateTime now,
  required DateTime? accelerometerAt,
  required DateTime? magnetometerAt,
}) {
  if (accelerometerAt == null || magnetometerAt == null) return null;
  final accelAge = now.difference(accelerometerAt);
  final magAge = now.difference(magnetometerAt);
  return accelAge > magAge ? accelAge : magAge;
}

/// اتجاه حي يُعرض: مستشعران حديثان معاً وقراءة صالحة هندسياً الآن.
/// قراءة غير موثوقة حديثة لا تُبقي اتجاهاً منعّماً أقدم معروضاً حياً.
bool compassHeadingLive(CompassHeading? compass, Duration? age) =>
    compass != null &&
    age != null &&
    !age.isNegative &&
    age <= compassMaxReadingAge &&
    compass.reliable;

/// بوابة صدق E1: قراءة حديثة وموثوقة ومجال طبيعي وميل مقبول فقط
/// تستحق تأكيداً أو اهتزازاً، مهما كان الفرق الزاوي صفراً.
/// مجال داخل النطاق الطبيعي مؤشر تقريبي، لا ضمان صحة معايرة.
bool compassReadingTrustworthy(CompassHeading? compass, Duration? age) =>
    compassHeadingLive(compass, age) &&
    compass!.fieldLooksNormal &&
    !compass.tiltTooLarge;

/// تأكيد المواجهة: داخل ±3° وبوابة الصدق مفتوحة معاً.
bool qiblaAlignmentConfirmed({
  required double? diffDegrees,
  required bool trustworthy,
}) =>
    trustworthy &&
    diffDegrees != null &&
    diffDegrees.abs() <= qiblaAlignmentWindowDegrees;
