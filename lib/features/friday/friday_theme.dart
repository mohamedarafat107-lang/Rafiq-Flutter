import 'package:flutter/material.dart';

import '../../app/theme/colors.dart';

/// منطق «إحساس الجمعة» فقط — ليس شاشة ولا قسماً منفصلاً.
/// موصول بالواجهة في بطل الصلاة (`prayer_hero.dart`): الجمعة
/// ذهبية دافئة في نهارها فقط بحدود مواقيت اليوم (`widgetSky`)،
/// مع شارة «يوم الجمعة»؛ فجرها وليلها يبقيان فجراً وليلاً.
abstract final class FridayTheme {
  static bool isFriday(DateTime date) => date.weekday == DateTime.friday;

  static const LinearGradient heroGradient = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [RafiqColors.goldSoft, RafiqColors.emerald],
  );

  /// دفء ذهبي خفيف فوق صورة الغروب نهار الجمعة، لا يطمس الصورة
  /// ولا ينافس حجاب قراءة النص.
  static LinearGradient get warmOverlay => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          RafiqColors.goldSoft.withValues(alpha: 0.16),
          Colors.transparent,
        ],
      );

  static const Color badgeBackground = RafiqColors.goldPale;
  static const Color badgeForeground = RafiqColors.emeraldDeep;
}
