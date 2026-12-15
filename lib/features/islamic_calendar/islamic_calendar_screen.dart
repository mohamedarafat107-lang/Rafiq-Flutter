import 'package:flutter/material.dart';

import '../../shared/widgets/placeholder_screen.dart';

class IslamicCalendarScreen extends StatelessWidget {
  const IslamicCalendarScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const PlaceholderScreen(
      title: 'التقويم الهجري',
      description: 'التقويم الهجري والمناسبات تأتي في مرحلة الأدوات.',
      icon: Icons.calendar_month_outlined,
    );
  }
}
