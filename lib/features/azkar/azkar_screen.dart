import 'package:flutter/material.dart';

import '../../shared/widgets/placeholder_screen.dart';

class AzkarScreen extends StatelessWidget {
  const AzkarScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const PlaceholderScreen(
      title: 'الأذكار',
      description: 'أذكار الصباح والمساء وأدعية المناسبات تأتي في مرحلة الأذكار والسبحة.',
      icon: Icons.favorite_outline,
    );
  }
}
