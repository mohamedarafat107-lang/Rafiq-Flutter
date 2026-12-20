/// مشهد رمضان مرسوماً خفيفاً: قمر يكبر مع الشهر، نجوم رحلته، فانوس
/// إفطار يتوهج بقرب المغرب، وقوس محراب ذهبي — التركيبات المعتمدة في
/// `RAFIQ-TRICKS.md` بلا صورة لكل حالة وبلا أنيميشن.
///
/// كلفة التشغيل على A52 (90Hz) بصدق، وهي سبب كل اختيار هنا:
/// - كل عنصر `CustomPaint` واحد داخل `RepaintBoundary`، يُرسم عند
///   تغيّر قيمه فعلاً فقط (`shouldRepaint` يقارن الحقول كلها)،
///   لا مع نبضة الثانية ولا مع التمرير.
/// - لا `BackdropFilter` حيّ، لا ظلال (`BoxShadow`/`MaskFilter.blur`)،
///   لا أنيميشن مستمر. توهج الفانوس والقمر تدرّج شعاعي واحد مرسوم
///   مرة، وهو أرخص ما يُشبه النور دون بلور.
/// - النجوم 29/30 نجمة في رسمة واحدة، لا 30 ويدجت.
/// - القمر مسار واحد (نصف دائرة + قطع ناقص للحدّ الفاصل) من رقم
///   اليوم؛ تزييني تقريبي معلن في الشاشة، ليس رصداً ولا دليل رؤية.
///
/// قياس السلاسة الفعلي (إطارات على هاتف عرفات) بوابة هاتف لا يُدّعى
/// هنا؛ ما يُثبت محلياً في الاختبارات هو عزل العدّاد عن المشهد.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/theme/colors.dart';

/// توهج فانوس الإفطار من تقدّم يوم الصيام (0 فجراً .. 1 مغرباً):
/// يبدأ خافتاً حيّاً لا مطفأً، ويزيد بهدوء ثم يشتدّ قرب المغرب،
/// ويكتمل عند الإفطار. دالة نقية حتى تُختبر حدودها ورتابتها.
double ramadanLanternGlow(double fastingProgressValue) {
  final progress = fastingProgressValue.clamp(0.0, 1.0);
  // منحنى هادئ: أغلب الزيادة في الثلث الأخير من اليوم، بلا قفزة.
  return 0.18 + 0.82 * math.pow(progress, 1.6).toDouble();
}

/// مسار الجزء المضيء من القمر داخل [rect].
///
/// [illumination] 0..1 من يوم الشهر الهجري (تزييني تقريبي)،
/// و[waxing] true في النصف الأول (النور يميناً كما يُرى عندنا،
/// وكما في المعاينة المعتمدة) وfalse في الثاني. الحدّ الفاصل
/// قطع ناقص نصف عرضه `r * |1 - 2f|` — هلالاً رفيعاً ثم بدراً
/// ثم ينقص، بلا صور وبلا حساب فلكي يُدّعى.
Path ramadanMoonLitPath(
  Rect rect,
  double illumination, {
  required bool waxing,
}) {
  final f = illumination.clamp(0.0, 1.0);
  final path = Path();
  if (f <= 0.005) return path;
  if (f >= 0.995) {
    return path..addOval(rect);
  }
  final r = rect.width / 2;
  final top = Offset(rect.center.dx, rect.top);
  path.moveTo(top.dx, top.dy);
  // الحافة المضيئة: نصف دائرة من القمة للقاع، يميناً في النصف
  // الأول ويساراً في الثاني. (الزوايا: 0 يمين، ‎π/2‎ قاع.)
  path.arcTo(rect, -math.pi / 2, waxing ? math.pi : -math.pi, false);
  // الحدّ الفاصل راجعاً من القاع للقمة: قبل المنتصف ينحني داخل
  // المضيء (هلال)، وبعده ينحني خارجه (أحدب يقترب من البدر).
  final terminatorRx = r * (1 - 2 * f).abs();
  final terminator = Rect.fromCenter(
    center: rect.center,
    width: terminatorRx * 2,
    height: rect.height,
  );
  final viaRight = waxing == (f < 0.5);
  path.arcTo(terminator, math.pi / 2, viaRight ? -math.pi : math.pi, false);
  return path..close();
}

/// قمر الشهر: قرص خافت يبقى ظاهراً حتى يُقرأ الهلال، ومضيء فوقه
/// بهالة تدرّج واحدة. [illumination] و[waxing] من يوم الشهر وحده.
class RamadanMoon extends StatelessWidget {
  const RamadanMoon({
    super.key,
    required this.illumination,
    required this.waxing,
    this.size = 92,
    this.semanticsLabel,
  });

  final double illumination;
  final bool waxing;
  final double size;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      image: true,
      label: semanticsLabel ?? 'قمر تزييني تقريبي من يوم الشهر',
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.square(size),
          painter: _MoonPainter(
            illumination: illumination.clamp(0.0, 1.0),
            waxing: waxing,
          ),
        ),
      ),
    );
  }
}

class _MoonPainter extends CustomPainter {
  const _MoonPainter({required this.illumination, required this.waxing});

  final double illumination;
  final bool waxing;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    // الهالة تملأ المربع والقرص أصغر منه، فلا تُقصّ عند الحواف.
    final r = size.width * 0.36;
    final rect = Rect.fromCircle(center: center, radius: r);

    if (illumination > 0.005) {
      final halo = Paint()
        ..shader = RadialGradient(
          colors: [
            RafiqColors.goldPale.withValues(alpha: 0.10 + 0.22 * illumination),
            RafiqColors.goldPale.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: size.width / 2));
      canvas.drawCircle(center, size.width / 2, halo);
    }

    // وجه القمر المظلم: حاضر دائماً بشعرة ذهبية، فيُقرأ الهلال
    // الرفيع قمراً لا خدشاً، و«قبل رمضان» قمراً ينتظر.
    canvas.drawCircle(
      center,
      r,
      Paint()..color = const Color(0xFF22312A).withValues(alpha: 0.82),
    );
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = RafiqColors.goldSoft.withValues(alpha: 0.45),
    );

    final lit = ramadanMoonLitPath(rect, illumination, waxing: waxing);
    if (illumination <= 0.005) return;
    canvas.drawPath(
      lit,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.25, -0.3),
          colors: [Color(0xFFFFF6DC), Color(0xFFE8D9AC)],
        ).createShader(rect),
    );
    // بقع هادئة مقصوصة بالمضيء وحده — خمس دوائر مرة واحدة، لا نسيج.
    canvas.save();
    canvas.clipPath(lit);
    final crater = Paint()
      ..color = const Color(0xFFCBB87E).withValues(alpha: 0.35);
    const spots = [
      (-0.35, -0.2, 0.16),
      (0.15, -0.45, 0.11),
      (0.35, 0.1, 0.19),
      (-0.1, 0.35, 0.13),
      (0.45, 0.5, 0.09),
    ];
    for (final (x, y, radius) in spots) {
      canvas.drawCircle(
        Offset(center.dx + x * r, center.dy + y * r),
        radius * r,
        crater,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MoonPainter oldDelegate) =>
      oldDelegate.illumination != illumination || oldDelegate.waxing != waxing;
}

/// نجوم رحلة الشهر: [monthLength] نجمة (29 أو 30 كما يحسمه التقويم
/// وضبط الرؤية، لا 30 مفترضة أبداً) على قوس هادئ — الماضي ذهبي،
/// اليوم محاط بدائرة، القادم خافت. بلا يوم حالي ([currentDay] null،
/// قبل الشهر أو بعده) كلها في حالتها الصادقة الواحدة.
class RamadanStars extends StatelessWidget {
  const RamadanStars({
    super.key,
    required this.monthLength,
    required this.currentDay,
    this.height = 34,
    this.allPast = false,
  });

  final int monthLength;

  /// يوم رمضان الحالي 1..[monthLength]، أو null خارج الشهر.
  final int? currentDay;
  final double height;

  /// بعد الشهر: النجوم كلها ذهبية (رحلة تمّت)، لا خافتة كأنها قادمة.
  final bool allPast;

  @override
  Widget build(BuildContext context) {
    final day = currentDay;
    return Semantics(
      image: true,
      label: day == null
          ? 'نجوم الشهر: $monthLength يوماً'
          : 'نجوم الشهر: اليوم $day من $monthLength',
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size(double.infinity, height),
          painter: _StarsPainter(
            monthLength: monthLength,
            currentDay: currentDay,
            allPast: allPast,
            textDirection: Directionality.of(context),
          ),
        ),
      ),
    );
  }
}

class _StarsPainter extends CustomPainter {
  const _StarsPainter({
    required this.monthLength,
    required this.currentDay,
    required this.allPast,
    required this.textDirection,
  });

  final int monthLength;
  final int? currentDay;
  final bool allPast;
  final TextDirection textDirection;

  /// نجمة بأربع شعلات (وميض) لا نجمة أطفال خماسية — أقرب لمعاينة
  /// المشهد وأهدأ.
  Path _sparkle(Offset center, double r) {
    final waist = r * 0.22;
    return Path()
      ..moveTo(center.dx, center.dy - r)
      ..quadraticBezierTo(
          center.dx + waist, center.dy - waist, center.dx + r, center.dy)
      ..quadraticBezierTo(
          center.dx + waist, center.dy + waist, center.dx, center.dy + r)
      ..quadraticBezierTo(
          center.dx - waist, center.dy + waist, center.dx - r, center.dy)
      ..quadraticBezierTo(
          center.dx - waist, center.dy - waist, center.dx, center.dy - r)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (monthLength <= 0 || size.width <= 0) return;
    final gold = Paint()..color = RafiqColors.goldSoft;
    final faint = Paint()
      ..color = RafiqColors.creamText.withValues(alpha: 0.38);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..color = RafiqColors.goldPale;
    // هامش حتى لا تُقصّ نجمة الطرف ولا دائرة اليوم.
    const margin = 10.0;
    final usable = size.width - margin * 2;
    final rtl = textDirection == TextDirection.rtl;
    for (var day = 1; day <= monthLength; day++) {
      final t = monthLength == 1 ? 0.5 : (day - 1) / (monthLength - 1);
      // الرحلة تبدأ من جهة القراءة: يميناً في العربية.
      final x = margin + (rtl ? 1 - t : t) * usable;
      // قوس خفيف يرتفع في المنتصف كما في المعاينة، لا خط مستقيم.
      final y = size.height * (0.72 - 0.44 * math.sin(math.pi * t));
      final center = Offset(x, y);
      final isToday = day == currentDay;
      final isPast = allPast || (currentDay != null && day < currentDay!);
      if (isToday) {
        canvas.drawCircle(center, 7.5, ring);
        canvas.drawPath(_sparkle(center, 5.2), gold);
      } else if (isPast) {
        canvas.drawPath(_sparkle(center, 4.2), gold);
      } else {
        canvas.drawCircle(center, 1.7, faint);
      }
    }
  }

  @override
  bool shouldRepaint(_StarsPainter oldDelegate) =>
      oldDelegate.monthLength != monthLength ||
      oldDelegate.currentDay != currentDay ||
      oldDelegate.allPast != allPast ||
      oldDelegate.textDirection != textDirection;
}

/// فانوس الإفطار خطّاً ذهبياً: سلسلة وغطاء وجسم سداسي الأضلاع
/// وشعلة، وتوهجه [glow] (0..1، من [ramadanLanternGlow]) يزيد
/// بقرب المغرب. لا أنيميشن وميض: النور يتغيّر عند حدود الشاشة
/// الدورية فقط، والعدّاد وحده حيّ بالثواني.
class RamadanLantern extends StatelessWidget {
  const RamadanLantern({
    super.key,
    required this.glow,
    this.size = 84,
    this.lineColor = RafiqColors.goldSoft,
  });

  final double glow;
  final double size;
  final Color lineColor;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size(size * 0.78, size),
          painter: _LanternPainter(
            glow: glow.clamp(0.0, 1.0),
            lineColor: lineColor,
          ),
        ),
      ),
    );
  }
}

class _LanternPainter extends CustomPainter {
  const _LanternPainter({required this.glow, required this.lineColor});

  final double glow;
  final Color lineColor;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    final bodyCenter = Offset(cx, h * 0.54);

    // التوهج أولاً خلف كل شيء: تدرّج شعاعي واحد، نصف قطره وشفافيته
    // من glow وحدهما.
    final glowRadius = w * (0.34 + 0.30 * glow);
    canvas.drawCircle(
      bodyCenter,
      glowRadius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            RafiqColors.goldPale.withValues(alpha: 0.12 + 0.5 * glow),
            RafiqColors.goldPale.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: bodyCenter, radius: glowRadius)),
    );

    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeJoin = StrokeJoin.round
      ..color = lineColor;
    final hairline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9
      ..color = lineColor.withValues(alpha: 0.65);

    // سلسلة وحلقة.
    canvas.drawLine(Offset(cx, 0), Offset(cx, h * 0.07), hairline);
    canvas.drawCircle(Offset(cx, h * 0.11), h * 0.04, line);
    // غطاء مقبّب.
    final cap = Path()
      ..moveTo(cx - w * 0.20, h * 0.26)
      ..quadraticBezierTo(cx, h * 0.10, cx + w * 0.20, h * 0.26)
      ..close();
    canvas.drawPath(cap, line);

    // الجسم: سداسي فانوس مصري، عريض في المنتصف.
    final body = Path()
      ..moveTo(cx - w * 0.20, h * 0.26)
      ..lineTo(cx + w * 0.20, h * 0.26)
      ..lineTo(cx + w * 0.36, h * 0.44)
      ..lineTo(cx + w * 0.28, h * 0.74)
      ..lineTo(cx - w * 0.28, h * 0.74)
      ..lineTo(cx - w * 0.36, h * 0.44)
      ..close();
    // زجاج دافئ يمتلئ بالتوهج قبل الخطوط.
    canvas.drawPath(
      body,
      Paint()
        ..color = RafiqColors.goldPale.withValues(alpha: 0.06 + 0.38 * glow),
    );
    canvas.drawPath(body, line);
    // أضلاع داخلية وحزامان.
    for (final dx in [-0.13, 0.13]) {
      final rib = Path()
        ..moveTo(cx + w * dx * 0.7, h * 0.26)
        ..lineTo(cx + w * dx * 1.5, h * 0.44)
        ..lineTo(cx + w * dx * 1.15, h * 0.74);
      canvas.drawPath(rib, hairline);
    }
    canvas.drawLine(Offset(cx - w * 0.36, h * 0.44),
        Offset(cx + w * 0.36, h * 0.44), hairline);
    canvas.drawLine(Offset(cx - w * 0.28, h * 0.74),
        Offset(cx + w * 0.28, h * 0.74), hairline);

    // الشعلة: قطرة تكبر وتسطع مع التوهج، لا ترقص.
    final flameH = h * (0.10 + 0.10 * glow);
    final flameW = w * (0.05 + 0.045 * glow);
    final flame = Path()
      ..moveTo(cx, bodyCenter.dy - flameH)
      ..quadraticBezierTo(cx + flameW, bodyCenter.dy - flameH * 0.1,
          cx + flameW * 0.8, bodyCenter.dy + flameH * 0.55)
      ..quadraticBezierTo(cx, bodyCenter.dy + flameH * 0.95, cx - flameW * 0.8,
          bodyCenter.dy + flameH * 0.55)
      ..quadraticBezierTo(
          cx - flameW, bodyCenter.dy - flameH * 0.1, cx, bodyCenter.dy - flameH)
      ..close();
    canvas.drawPath(
      flame,
      Paint()
        ..color = const Color(0xFFFFE3A3).withValues(alpha: 0.35 + 0.65 * glow),
    );

    // قاعدة ودلّاية.
    final base = Path()
      ..moveTo(cx - w * 0.28, h * 0.74)
      ..lineTo(cx + w * 0.28, h * 0.74)
      ..lineTo(cx, h * 0.88)
      ..close();
    canvas.drawPath(base, line);
    canvas.drawLine(Offset(cx, h * 0.88), Offset(cx, h * 0.94), hairline);
    canvas.drawCircle(
      Offset(cx, h * 0.97),
      h * 0.028,
      Paint()..color = lineColor,
    );
  }

  @override
  bool shouldRepaint(_LanternPainter oldDelegate) =>
      oldDelegate.glow != glow || oldDelegate.lineColor != lineColor;
}

/// قوس محراب بخطين ذهبيين حول المشهد كله — لا صورة في بطاقة
/// (التركيبة الملكية المعتمدة). يُرسم فوق الخلفية ولا يقصّها:
/// المسجد والفوانيس يبقيان ظاهرين داخل القوس وحوله.
class RamadanArchFrame extends StatelessWidget {
  const RamadanArchFrame({
    super.key,
    this.color = RafiqColors.goldSoft,
    this.child,
  });

  final Color color;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: _ArchPainter(color: color),
        child: child,
      ),
    );
  }
}

class _ArchPainter extends CustomPainter {
  const _ArchPainter({required this.color});

  final Color color;

  Path _arch(Rect rect) {
    // قوس مدبّب: جانبان مستقيمان، كتفان منحنيان، وقمة واحدة في
    // المنتصف كما في المعاينة — لا قوس نصف دائرة روماني.
    final apex = Offset(rect.center.dx, rect.top);
    final shoulderY = rect.top + rect.height * 0.30;
    return Path()
      ..moveTo(rect.left, rect.bottom)
      ..lineTo(rect.left, shoulderY)
      ..cubicTo(
        rect.left,
        rect.top + rect.height * 0.13,
        rect.left + rect.width * 0.20,
        rect.top + rect.height * 0.075,
        apex.dx,
        apex.dy,
      )
      ..cubicTo(
        rect.right - rect.width * 0.20,
        rect.top + rect.height * 0.075,
        rect.right,
        rect.top + rect.height * 0.13,
        rect.right,
        shoulderY,
      )
      ..lineTo(rect.right, rect.bottom);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final outer = Rect.fromLTWH(1, 6, size.width - 2, size.height - 6);
    canvas.drawPath(
      _arch(outer),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = color.withValues(alpha: 0.9),
    );
    canvas.drawPath(
      _arch(outer.deflate(5)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.7
        ..color = color.withValues(alpha: 0.55),
    );
    // معيّن صغير على القمة كما في المعاينة.
    final apex = Offset(size.width / 2, 6);
    final diamond = Path()
      ..moveTo(apex.dx, apex.dy - 6)
      ..lineTo(apex.dx + 4.5, apex.dy)
      ..lineTo(apex.dx, apex.dy + 6)
      ..lineTo(apex.dx - 4.5, apex.dy)
      ..close();
    canvas.drawPath(diamond, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_ArchPainter oldDelegate) => oldDelegate.color != color;
}

/// خط شعرة لما فات من يوم الصيام (أو من الختمة): مسار خافت
/// وذهبي فوقه بقدر [value]، من جهة القراءة. بلا نسبة مئوية
/// وبلا لون إنذار — تقدّم يُرى لا درجة تُجلد.
class RamadanHairlineProgress extends StatelessWidget {
  const RamadanHairlineProgress({
    super.key,
    required this.value,
    required this.trackColor,
    this.fillColor = RafiqColors.goldSoft,
  });

  final double value;
  final Color trackColor;
  final Color fillColor;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: SizedBox(
          height: 3,
          child: Stack(
            children: [
              Positioned.fill(child: ColoredBox(color: trackColor)),
              FractionallySizedBox(
                // AlignmentDirectional: الامتلاء من يمين العربية.
                // heightFactor صريح: بدونه صندوق اللون بارتفاع صفر
                // وخطّ لا يُرى (كشفه الرسم البصري لا الاختبار).
                alignment: AlignmentDirectional.centerStart,
                widthFactor: value.clamp(0.0, 1.0),
                heightFactor: 1,
                child: ColoredBox(color: fillColor),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
