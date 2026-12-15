import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// خطوط رفيق: Tajawal للواجهة، Amiri للقرآن واسم «رفيق».
/// ملاحظة: google_fonts حل المرحلة الأولى؛ الهدف النهائي تضمين الخطوط
/// في assets/fonts حتى يعمل التطبيق دون إنترنت.
abstract final class RafiqTypography {
  static TextTheme textTheme(Brightness brightness, Color onSurface) {
    final base = brightness == Brightness.dark
        ? ThemeData.dark().textTheme
        : ThemeData.light().textTheme;
    return GoogleFonts.tajawalTextTheme(base).apply(
      bodyColor: onSurface,
      displayColor: onSurface,
    );
  }

  /// اسم «رفيق» والعناوين القرآنية بخط أميري.
  static TextStyle amiri({
    double fontSize = 28,
    FontWeight fontWeight = FontWeight.w700,
    Color? color,
    double height = 1.4,
  }) {
    return GoogleFonts.amiri(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
    );
  }
}
