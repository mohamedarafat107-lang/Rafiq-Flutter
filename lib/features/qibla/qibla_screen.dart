import 'package:flutter/material.dart';

import '../../shared/widgets/placeholder_screen.dart';

class QiblaScreen extends StatelessWidget {
  const QiblaScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const PlaceholderScreen(
      title: 'القبلة',
      description: 'بوصلة القبلة والمسافة إلى مكة تأتي في مرحلة القبلة والأدوات.',
      icon: Icons.explore_outlined,
    );
  }
}
