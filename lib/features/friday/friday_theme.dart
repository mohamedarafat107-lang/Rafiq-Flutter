import 'package:flutter/material.dart';

import '../../app/theme/colors.dart';

/// منطق «إحساس الجمعة» فقط — ليس شاشة ولا قسماً منفصلاً.
/// يوم الجمعة يغلب التلوين الذهبي الدافئ على الرئيسية،
/// ويُفعَّل فعلياً مع بطل الرئيسية في مرحلة الواجهة.
abstract final class FridayTheme {
  static bool isFriday(DateTime date) => date.weekday == DateTime.friday;

  static const LinearGradient heroGradient = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [RafiqColors.goldSoft, RafiqColors.emerald],
  );
}
