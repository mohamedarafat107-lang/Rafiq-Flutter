import 'package:flutter/material.dart';

import '../../shared/widgets/placeholder_screen.dart';

class PrayerScreen extends StatelessWidget {
  const PrayerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const PlaceholderScreen(
      title: 'الصلاة',
      description: 'مواقيت الصلاة والأذان ومتابعة الصلوات تأتي في مرحلة نظام المواقيت.',
      icon: Icons.mosque_outlined,
    );
  }
}
