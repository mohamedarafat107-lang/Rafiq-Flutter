import 'package:flutter/material.dart';

import '../../shared/widgets/placeholder_screen.dart';

class TasbeehScreen extends StatelessWidget {
  const TasbeehScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const PlaceholderScreen(
      title: 'السبحة',
      description: 'السبحة الإلكترونية تأتي في مرحلة الأذكار والسبحة.',
      icon: Icons.radio_button_checked,
    );
  }
}
