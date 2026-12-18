import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../../app/navigation_provider.dart';
import '../../app/theme/colors.dart';
import '../../app/theme/typography.dart';
import 'qibla_math.dart';
import 'wmm2025.dart';

/// شاشة القبلة (المرحلة الخامسة):
/// موقع GPS بصلاحيات واضحة، اتجاه كروي دقيق للكعبة، بوصلة حية
/// من المغناطيسية + التسارع مع تعويض الميل وتنعيم دائري، مسافة
/// تقريبية، وبديل يدوي (مدينة مصرية) موسوم بوضوح عند تعذّر GPS.
///
/// E1: اتجاه البوصلة المغناطيسي يُصحَّح مرة واحدة بانحراف WMM2025
/// المحلي إلى الشمال الحقيقي؛ رقم القبلة نفسه لا يتغير. لا تأكيد
/// ولا اهتزاز إلا بقراءة حديثة موثوقة ومجال طبيعي وميل مقبول، ولا
/// اتجاه حي من قراءة متجمدة.

enum _LocationState {
  idle,
  loading,
  gpsReady,
  manualReady,
  serviceDisabled,
  permissionDenied,
  permissionDeniedForever,
  failed,
}

class QiblaScreen extends ConsumerStatefulWidget {
  const QiblaScreen({super.key});

  @override
  ConsumerState<QiblaScreen> createState() => _QiblaScreenState();
}

class _QiblaScreenState extends ConsumerState<QiblaScreen> {
  _LocationState _locationState = _LocationState.idle;
  double? _latitude;
  double? _longitude;
  double? _gpsAccuracyMeters;
  EgyptianCity? _manualCity;
  double? _declinationDegrees;
  bool _triedLocateOnce = false;

  StreamSubscription<AccelerometerEvent>? _accelSub;
  StreamSubscription<MagnetometerEvent>? _magSub;
  Vector3? _accel;
  Vector3? _mag;
  CompassHeading? _compass;
  double _displayHeading = 0;
  bool _hasHeading = false;
  bool _sensorError = false;
  bool _sensorSilent = false;
  Timer? _sensorWatchdog;
  DateTime _lastCompassPaint = DateTime.fromMillisecondsSinceEpoch(0);
  bool _wasAligned = false;
  DateTime? _lastAccelAt;
  DateTime? _lastMagAt;
  Timer? _staleTimer;

  bool get _hasLocation => _latitude != null && _longitude != null;
  double? get _bearing =>
      _hasLocation ? qiblaBearingDegrees(_latitude!, _longitude!) : null;
  double? get _distanceKm =>
      _hasLocation ? distanceToKaabaKm(_latitude!, _longitude!) : null;

  /// قِدَم أقدم المستشعرين: توقف التسارع أو المغناطيسية وحده يكفي.
  Duration? get _readingAge => oldestSensorAge(
        now: DateTime.now(),
        accelerometerAt: _lastAccelAt,
        magnetometerAt: _lastMagAt,
      );

  bool get _hasFreshReading =>
      _compass != null &&
      _readingAge != null &&
      !_readingAge!.isNegative &&
      _readingAge! <= compassMaxReadingAge;

  /// اتجاه حي: مستشعران حديثان وقراءة صالحة الآن، لا اتجاه أقدم.
  bool get _hasLiveHeading =>
      _hasHeading && compassHeadingLive(_compass, _readingAge);

  bool get _trustworthy =>
      _hasLiveHeading && compassReadingTrustworthy(_compass, _readingAge);

  /// اتجاه العرض الحقيقي: تصحيح واحد من المغناطيسي المنعّم.
  double get _trueHeading => _declinationDegrees == null
      ? _displayHeading
      : trueHeadingDegrees(_displayHeading, _declinationDegrees!);

  void _computeDeclination(double altitudeMeters) {
    _declinationDegrees = _hasLocation
        ? magneticDeclinationDegrees(
            latitude: _latitude!,
            longitude: _longitude!,
            altitudeMeters: altitudeMeters.clamp(-500.0, 9000.0),
            date: DateTime.now(),
          )
        : null;
  }

  @override
  void dispose() {
    _stopCompass();
    super.dispose();
  }

  // ------------------------------------------------------------ البوصلة
  void _startCompass() {
    if (_magSub != null) return;
    _sensorError = false;
    _sensorSilent = false;
    _sensorWatchdog?.cancel();
    _sensorWatchdog = Timer(const Duration(seconds: 4), () {
      if (mounted && !_hasHeading) {
        setState(() => _sensorSilent = true);
      }
    });
    // توقف التدفق بعد أول قراءة: إعادة رسم عند تجاوز حد القِدَم حتى
    // يسقط الاتجاه المتجمد من العرض الحي بلا انتظار قراءة جديدة.
    _staleTimer?.cancel();
    _staleTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _hasHeading && !_hasFreshReading) {
        setState(() => _wasAligned = false);
      }
    });
    _accelSub = accelerometerEvents.listen(
      (event) {
        final next = Vector3(event.x, event.y, event.z);
        _accel = _accel?.lowPass(next, 0.2) ?? next;
        _lastAccelAt = DateTime.now();
      },
      onError: (_) => _onSensorError(),
      onDone: _onSensorError,
      cancelOnError: true,
    );
    _magSub = magnetometerEvents.listen(
      (event) {
        final next = Vector3(event.x, event.y, event.z);
        _mag = _mag?.lowPass(next, 0.2) ?? next;
        _lastMagAt = DateTime.now();
        _updateHeading();
      },
      onError: (_) => _onSensorError(),
      onDone: _onSensorError,
      cancelOnError: true,
    );
  }

  void _stopCompass() {
    _accelSub?.cancel();
    _magSub?.cancel();
    _accelSub = null;
    _magSub = null;
    _sensorWatchdog?.cancel();
    _staleTimer?.cancel();
    _lastAccelAt = null;
    _lastMagAt = null;
    // لا نعرض اتجاهاً قديماً على أنه حي عند العودة للتبويب، ولا
    // نخلط أول قراءة جديدة بمتجهات منَعّمة من جلسة سابقة.
    _accel = null;
    _mag = null;
    _compass = null;
    _hasHeading = false;
    _wasAligned = false;
  }

  void _onSensorError() {
    // إلغاء الاشتراكين وتصفيرهما حتى تنجح إعادة المحاولة عند
    // العودة للتبويب؛ بدونهما يمنع حارس _startCompass أي إعادة بدء.
    _accelSub?.cancel();
    _magSub?.cancel();
    _accelSub = null;
    _magSub = null;
    _sensorWatchdog?.cancel();
    _staleTimer?.cancel();
    _lastAccelAt = null;
    _lastMagAt = null;
    if (!mounted) return;
    setState(() {
      _sensorError = true;
      _hasHeading = false;
    });
  }

  void _updateHeading() {
    final accel = _accel;
    final mag = _mag;
    if (accel == null || mag == null || !mounted) return;
    final heading = compassHeading(accelerometer: accel, magnetometer: mag);
    // تخفيف إعادة الرسم: 20 مرة/ثانية تكفي لحركة ناعمة.
    final now = DateTime.now();
    if (now.difference(_lastCompassPaint).inMilliseconds < 50 && _hasHeading) {
      return;
    }
    _lastCompassPaint = now;
    setState(() {
      _compass = heading;
      if (heading.reliable) {
        _displayHeading = _hasHeading
            ? smoothHeading(_displayHeading, heading.headingDegrees, 0.35)
            : heading.headingDegrees;
        _hasHeading = true;
        _sensorSilent = false;
      }
    });
    _checkAlignment();
  }

  void _checkAlignment() {
    final bearing = _bearing;
    if (bearing == null || !_hasLiveHeading) {
      _wasAligned = false;
      return;
    }
    final diff = signedAngularDifference(_trueHeading, bearing);
    final aligned = qiblaAlignmentConfirmed(
      diffDegrees: diff,
      trustworthy: _trustworthy,
    );
    if (aligned && !_wasAligned) {
      HapticFeedback.mediumImpact();
    }
    _wasAligned = aligned;
  }

  // -------------------------------------------------------------- الموقع
  Future<void> _locate() async {
    setState(() => _locationState = _LocationState.loading);
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          setState(() => _locationState = _LocationState.serviceDisabled);
        }
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        if (mounted) {
          setState(() => _locationState = _LocationState.permissionDenied);
        }
        return;
      }
      if (permission == LocationPermission.deniedForever) {
        if (mounted) {
          setState(
            () => _locationState = _LocationState.permissionDeniedForever,
          );
        }
        return;
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );
      if (!mounted) return;
      setState(() {
        _latitude = position.latitude;
        _longitude = position.longitude;
        _gpsAccuracyMeters = position.accuracy;
        _manualCity = null;
        _computeDeclination(position.altitude);
        _locationState = _LocationState.gpsReady;
      });
    } on TimeoutException {
      if (mounted) {
        setState(() => _locationState = _LocationState.failed);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _locationState = _LocationState.failed);
      }
    }
  }

  void _useManualCity(EgyptianCity city) {
    setState(() {
      _manualCity = city;
      _latitude = city.latitude;
      _longitude = city.longitude;
      _gpsAccuracyMeters = null;
      _computeDeclination(0);
      _locationState = _LocationState.manualReady;
    });
  }

  Future<void> _pickCity() async {
    final city = await showModalBottomSheet<EgyptianCity>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(
                'اختر مدينتك (بديل يدوي تقريبي — ليس موقعك الفعلي)',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            for (final city in egyptianCities)
              ListTile(
                leading: const Icon(
                  Icons.location_city_outlined,
                  color: RafiqColors.gold,
                ),
                title: Text(city.name),
                subtitle: Text(
                  'اتجاه القبلة منها ≈ '
                  '${qiblaBearingDegrees(city.latitude, city.longitude).round()}°',
                ),
                onTap: () => Navigator.of(context).pop(city),
              ),
          ],
        ),
      ),
    );
    if (city != null && mounted) _useManualCity(city);
  }

  // ---------------------------------------------------------------- بناء
  @override
  Widget build(BuildContext context) {
    // البوصلة وGPS يعملان فقط وتبويب القبلة ظاهر (IndexedStack يبقي
    // الشاشة حية) حتى لا نستهلك حساسات أو نطلب صلاحية عند فتح التطبيق.
    ref.listen<int>(shellTabProvider, (previous, next) {
      if (next == 4) {
        _startCompass();
        if (!_triedLocateOnce) {
          _triedLocateOnce = true;
          _locate();
        }
      } else {
        _stopCompass();
      }
    });

    final theme = Theme.of(context);
    final bearing = _bearing;
    final diff = (bearing != null && _hasLiveHeading)
        ? signedAngularDifference(_trueHeading, bearing)
        : null;
    final aligned = qiblaAlignmentConfirmed(
      diffDegrees: diff,
      trustworthy: _trustworthy,
    );

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            Text(
              'القبلة',
              style: RafiqTypography.amiri(
                fontSize: 34,
                color: theme.colorScheme.onSurface,
              ),
            ),
            Text(
              'وجّه أعلى الهاتف حتى يصل مؤشر الكعبة الذهبي إلى السهم العلوي',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            _LocationCard(
              state: _locationState,
              manualCity: _manualCity,
              gpsAccuracyMeters: _gpsAccuracyMeters,
              onLocate: _locate,
              onPickCity: _pickCity,
            ),
            const SizedBox(height: 16),
            if (bearing != null) ...[
              _CompassDial(
                headingDegrees: _trueHeading,
                bearingDegrees: bearing,
                hasHeading: _hasLiveHeading,
                aligned: aligned,
              ),
              const SizedBox(height: 12),
              _BearingSummary(
                bearing: bearing,
                distanceKm: _distanceKm!,
                diff: diff,
                aligned: aligned,
                hasHeading: _hasLiveHeading,
                trustworthy: _trustworthy,
                stale: _hasHeading && !_hasFreshReading,
              ),
              const SizedBox(height: 12),
            ],
            _CalibrationCard(
              compass: _compass,
              hasHeading: _hasFreshReading,
              sensorError: _sensorError,
              sensorSilent: _sensorSilent,
              declinationDegrees: _declinationDegrees,
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------- بطاقة الموقع
class _LocationCard extends StatelessWidget {
  const _LocationCard({
    required this.state,
    required this.manualCity,
    required this.gpsAccuracyMeters,
    required this.onLocate,
    required this.onPickCity,
  });

  final _LocationState state;
  final EgyptianCity? manualCity;
  final double? gpsAccuracyMeters;
  final VoidCallback onLocate;
  final VoidCallback onPickCity;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (icon, title, subtitle) = switch (state) {
      _LocationState.idle => (
          Icons.my_location_outlined,
          'لم يُحدَّد الموقع بعد',
          'اضغط «تحديد موقعي» لحساب اتجاه القبلة من مكانك.',
        ),
      _LocationState.loading => (
          Icons.gps_not_fixed,
          'جارٍ تحديد الموقع…',
          'قد يستغرق ذلك ثواني، خاصة داخل المباني.',
        ),
      _LocationState.gpsReady => (
          Icons.gps_fixed,
          'الموقع من GPS',
          gpsAccuracyMeters == null
              ? 'تم تحديد موقعك.'
              : 'دقة الموقع التقريبية ±${gpsAccuracyMeters!.round()} متر.',
        ),
      _LocationState.manualReady => (
          Icons.location_city_outlined,
          'بديل يدوي: ${manualCity?.name ?? ''}',
          'هذا اتجاه تقريبي من مركز المدينة المختارة، وليس موقعك الفعلي.',
        ),
      _LocationState.serviceDisabled => (
          Icons.location_off_outlined,
          'خدمة الموقع متوقفة في الهاتف',
          'فعّل «الموقع» من إعدادات الهاتف ثم حدّث، أو اختر مدينتك يدوياً.',
        ),
      _LocationState.permissionDenied => (
          Icons.location_disabled_outlined,
          'لم تُمنح صلاحية الموقع',
          'القبلة تحتاج موقعك لحساب الاتجاه. امنح الصلاحية أو اختر مدينتك يدوياً.',
        ),
      _LocationState.permissionDeniedForever => (
          Icons.location_disabled_outlined,
          'صلاحية الموقع مرفوضة نهائياً',
          'فعّلها من إعدادات التطبيق في الهاتف، أو اختر مدينتك يدوياً.',
        ),
      _LocationState.failed => (
          Icons.gps_off_outlined,
          'تعذّر تحديد الموقع',
          'ربما لا توجد إشارة GPS الآن. جرّب قرب نافذة، أو اختر مدينتك يدوياً.',
        ),
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: RafiqColors.gold),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(title, style: theme.textTheme.titleMedium),
                ),
                if (state == _LocationState.loading)
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(subtitle, style: theme.textTheme.bodySmall),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: state == _LocationState.loading ? null : onLocate,
                  icon: const Icon(Icons.my_location),
                  label: Text(
                    state == _LocationState.gpsReady
                        ? 'تحديث الموقع'
                        : 'تحديد موقعي',
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: onPickCity,
                  icon: const Icon(Icons.location_city_outlined),
                  label: const Text('اختيار مدينة يدوياً'),
                ),
                if (state == _LocationState.serviceDisabled)
                  TextButton.icon(
                    onPressed: () => Geolocator.openLocationSettings(),
                    icon: const Icon(Icons.settings_outlined),
                    label: const Text('فتح إعدادات الموقع'),
                  ),
                if (state == _LocationState.permissionDeniedForever)
                  TextButton.icon(
                    onPressed: () => Geolocator.openAppSettings(),
                    icon: const Icon(Icons.settings_outlined),
                    label: const Text('فتح إعدادات التطبيق'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------- قرص البوصلة
class _CompassDial extends StatelessWidget {
  const _CompassDial({
    required this.headingDegrees,
    required this.bearingDegrees,
    required this.hasHeading,
    required this.aligned,
  });

  final double headingDegrees;
  final double bearingDegrees;
  final bool hasHeading;
  final bool aligned;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final size = math.min(MediaQuery.sizeOf(context).width - 32, 340.0);
    return Center(
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // القرص يدور عكس اتجاه الهاتف، ومؤشر الكعبة مثبّت على
            // درجة القبلة داخل القرص؛ يصل للأعلى عند المواجهة الصحيحة.
            Transform.rotate(
              angle: hasHeading ? -headingDegrees * math.pi / 180 : 0,
              child: CustomPaint(
                size: Size(size, size),
                painter: _DialPainter(
                  bearingDegrees: bearingDegrees,
                  aligned: aligned,
                  isDark: theme.brightness == Brightness.dark,
                  textColor: theme.colorScheme.onSurface,
                ),
              ),
            ),
            // سهم ثابت أعلى القرص = اتجاه أعلى الهاتف.
            Positioned(
              top: 0,
              child: Icon(
                Icons.arrow_drop_down,
                size: 40,
                color: aligned ? RafiqColors.gold : RafiqColors.emeraldSoft,
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.mosque_outlined,
                  size: 34,
                  color: aligned
                      ? RafiqColors.gold
                      : theme.colorScheme.onSurface.withValues(alpha: 0.55),
                ),
                Text(
                  '${bearingDegrees.round()}°',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: aligned ? RafiqColors.gold : null,
                  ),
                ),
                Text('اتجاه القبلة', style: theme.textTheme.bodySmall),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DialPainter extends CustomPainter {
  const _DialPainter({
    required this.bearingDegrees,
    required this.aligned,
    required this.isDark,
    required this.textColor,
  });

  final double bearingDegrees;
  final bool aligned;
  final bool isDark;
  final Color textColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 6;

    final facePaint = Paint()
      ..color = isDark ? RafiqColors.nightCard : RafiqColors.ivoryCard;
    canvas.drawCircle(center, radius, facePaint);
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = aligned ? 3.5 : 2
      ..color =
          aligned ? RafiqColors.gold : RafiqColors.gold.withValues(alpha: 0.55);
    canvas.drawCircle(center, radius, ringPaint);
    canvas.drawCircle(
      center,
      radius * 0.78,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = textColor.withValues(alpha: 0.15),
    );

    // علامات الدرجات كل 10°، وأطول كل 30°.
    final tickPaint = Paint()
      ..strokeWidth = 1.6
      ..color = textColor.withValues(alpha: 0.45);
    for (var deg = 0; deg < 360; deg += 10) {
      final rad = deg * math.pi / 180;
      final long = deg % 30 == 0;
      final inner = radius - (long ? 16 : 9);
      canvas.drawLine(
        center + Offset(math.sin(rad) * inner, -math.cos(rad) * inner),
        center +
            Offset(
              math.sin(rad) * (radius - 3),
              -math.cos(rad) * (radius - 3),
            ),
        tickPaint,
      );
    }

    // الجهات الأربع.
    const labels = {0: 'ش', 90: 'ق', 180: 'ج', 270: 'غ'};
    labels.forEach((deg, label) {
      final rad = deg * math.pi / 180;
      final pos = center +
          Offset(
            math.sin(rad) * (radius - 34),
            -math.cos(rad) * (radius - 34),
          );
      _drawLabel(canvas, label, pos, deg == 0);
    });

    // مؤشر الكعبة: معيّن ذهبي على درجة القبلة + خط نحو المركز.
    final rad = bearingDegrees * math.pi / 180;
    final dir = Offset(math.sin(rad), -math.cos(rad));
    final markerCenter = center + dir * (radius - 30);
    canvas.drawLine(
      center + dir * (radius * 0.30),
      center + dir * (radius - 46),
      Paint()
        ..strokeWidth = 3
        ..color = RafiqColors.gold.withValues(alpha: aligned ? 1 : 0.75),
    );
    final diamond = Path()
      ..moveTo(markerCenter.dx, markerCenter.dy - 13)
      ..lineTo(markerCenter.dx + 10, markerCenter.dy)
      ..lineTo(markerCenter.dx, markerCenter.dy + 13)
      ..lineTo(markerCenter.dx - 10, markerCenter.dy)
      ..close();
    canvas.drawPath(
      diamond,
      Paint()..color = aligned ? RafiqColors.gold : RafiqColors.emerald,
    );
    canvas.drawPath(
      diamond,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = RafiqColors.gold,
    );
  }

  void _drawLabel(Canvas canvas, String text, Offset pos, bool north) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w800,
          color: north ? RafiqColors.gold : textColor.withValues(alpha: 0.7),
        ),
      ),
      textDirection: TextDirection.rtl,
    )..layout();
    painter.paint(
      canvas,
      pos - Offset(painter.width / 2, painter.height / 2),
    );
  }

  @override
  bool shouldRepaint(_DialPainter oldDelegate) =>
      oldDelegate.bearingDegrees != bearingDegrees ||
      oldDelegate.aligned != aligned ||
      oldDelegate.isDark != isDark ||
      oldDelegate.textColor != textColor;
}

// ------------------------------------------------------------ ملخص الاتجاه
class _BearingSummary extends StatelessWidget {
  const _BearingSummary({
    required this.bearing,
    required this.distanceKm,
    required this.diff,
    required this.aligned,
    required this.hasHeading,
    required this.trustworthy,
    required this.stale,
  });

  final double bearing;
  final double distanceKm;
  final double? diff;
  final bool aligned;
  final bool hasHeading;
  final bool trustworthy;
  final bool stale;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final guidance = stale
        ? 'توقفت قراءات البوصلة؛ لا نعرض اتجاهاً قديماً على أنه حي. اتجاه القبلة ${bearing.round()}° من الشمال.'
        : !hasHeading
            ? 'البوصلة غير متاحة الآن؛ اتجاه القبلة ${bearing.round()}° من الشمال.'
            : !trustworthy
                ? 'قراءة البوصلة غير موثوقة الآن؛ عايِرها وابتعد عن المعادن قبل الاعتماد على الاتجاه.'
                : aligned
                    ? 'أنت تواجه القبلة الآن — تقبّل الله.'
                    : diff! > 0
                        ? 'أدر الهاتف يميناً ${diff!.abs().round()}° تقريباً.'
                        : 'أدر الهاتف يساراً ${diff!.abs().round()}° تقريباً.';
    return Card(
      color: aligned
          ? RafiqColors.gold.withValues(alpha: 0.16)
          : theme.cardTheme.color,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(
              guidance,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: aligned ? RafiqColors.gold : null,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _Stat(
                  icon: Icons.explore_outlined,
                  label: 'اتجاه القبلة',
                  value: '${bearing.toStringAsFixed(1)}°',
                ),
                _Stat(
                  icon: Icons.straighten_outlined,
                  label: 'المسافة للكعبة تقريباً',
                  value: '${distanceKm.round()} كم',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Icon(icon, color: RafiqColors.gold, size: 20),
        const SizedBox(height: 4),
        Text(
          value,
          style: theme.textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        Text(label, style: theme.textTheme.bodySmall),
      ],
    );
  }
}

// ----------------------------------------------------- المعايرة والتنبيهات
class _CalibrationCard extends StatelessWidget {
  const _CalibrationCard({
    required this.compass,
    required this.hasHeading,
    required this.sensorError,
    required this.sensorSilent,
    required this.declinationDegrees,
  });

  final CompassHeading? compass;
  final bool hasHeading;
  final bool sensorError;
  final bool sensorSilent;
  final double? declinationDegrees;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final warnings = <String>[
      if (sensorError || sensorSilent)
        'لا تصل قراءات من حساس البوصلة في هذا الهاتف — قد لا يوجد حساس مغناطيسي. يمكنك الاعتماد على درجة اتجاه القبلة المعروضة مع بوصلة خارجية.',
      if (hasHeading && compass != null && !compass!.reliable)
        'قراءة الحساسات غير مستقرة الآن؛ حرّك الهاتف بعيداً عن أي معدن وحاول مجدداً.',
      if (hasHeading && compass != null && !compass!.fieldLooksNormal)
        'المجال المغناطيسي حولك غير طبيعي (${compass!.fieldMagnitudeMicroTesla.round()} ميكروتسلا) — ابتعد عن المعادن والمغناطيس والأجهزة الكهربائية وعايِر البوصلة.',
      if (hasHeading && compass != null && compass!.tiltTooLarge)
        'الهاتف مائل كثيراً؛ أمسكه مستوياً قدر الإمكان لدقة أفضل.',
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.compass_calibration_outlined,
                    color: RafiqColors.gold),
                const SizedBox(width: 10),
                Text('معايرة البوصلة', style: theme.textTheme.titleMedium),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'إذا بدا الاتجاه غير دقيق: حرّك الهاتف في الهواء على شكل رقم 8 '
              'عدة مرات، بعيداً عن المعادن والمغناطيس وغطاء الهاتف المغناطيسي. '
              'يُصحَّح اتجاه البوصلة من الشمال المغناطيسي إلى الحقيقي '
              'محلياً دون إنترنت.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Text(
              'تنبيه: مجال مغناطيسي داخل النطاق الطبيعي لا يعني أن '
              'معايرة الهاتف صحيحة بالضرورة؛ قد يخطئ حساس الهاتف '
              'بدرجات عدة رغم صحة الحساب، خاصة داخل المباني وقرب '
              'المعادن. عند الشك عايِر البوصلة وقارن باتجاه معروف، '
              'واعتمد درجة القبلة المعروضة لا السهم وحده.',
              style: theme.textTheme.bodySmall,
            ),
            if (declinationDegrees != null) ...[
              const SizedBox(height: 8),
              Text(
                'صُحّح الانحراف المغناطيسي '
                '${declinationDegrees! >= 0 ? '+' : ''}'
                '${declinationDegrees!.toStringAsFixed(1)}° — نموذج WMM2025',
                style: theme.textTheme.bodySmall,
              ),
            ],
            for (final warning in warnings) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: RafiqColors.gold.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.warning_amber_outlined,
                      color: RafiqColors.gold,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(warning, style: theme.textTheme.bodySmall),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
