import 'package:flutter/material.dart';

import 'colors.dart';
import 'typography.dart';

/// ثيمات رفيق: فاتح عاجي وداكن أخضر عميق دافئ، بهوية واحدة.
abstract final class RafiqTheme {
  static ThemeData light() {
    const scheme = ColorScheme.light(
      primary: RafiqColors.emerald,
      onPrimary: Colors.white,
      secondary: RafiqColors.gold,
      onSecondary: RafiqColors.ink,
      surface: RafiqColors.ivoryCard,
      onSurface: RafiqColors.ink,
    );
    return _base(scheme, RafiqColors.ivory);
  }

  static ThemeData dark() {
    const scheme = ColorScheme.dark(
      primary: RafiqColors.emeraldSoft,
      onPrimary: Colors.white,
      secondary: RafiqColors.goldSoft,
      onSecondary: RafiqColors.nightBackground,
      surface: RafiqColors.nightCard,
      onSurface: RafiqColors.creamText,
    );
    return _base(scheme, RafiqColors.nightBackground);
  }

  static ThemeData _base(ColorScheme scheme, Color background) {
    return ThemeData(
      // Material 3 هو الافتراضي في Flutter الحديث؛
      // خاصية useMaterial3 نفسها مهجورة فلا تُكتب.
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      textTheme: RafiqTypography.textTheme(scheme.brightness, scheme.onSurface),
      appBarTheme: AppBarThemeData(
        backgroundColor: background,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        centerTitle: true,
      ),
      cardTheme: CardThemeData(
        color: scheme.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: scheme.secondary.withValues(alpha: 0.35)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surface,
        indicatorColor: scheme.secondary.withValues(alpha: 0.25),
        labelTextStyle: WidgetStatePropertyAll(
          TextStyle(color: scheme.onSurface, fontSize: 12),
        ),
      ),
    );
  }
}
