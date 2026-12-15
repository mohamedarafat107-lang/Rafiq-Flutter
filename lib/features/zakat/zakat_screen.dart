import 'package:flutter/material.dart';

import '../../shared/widgets/placeholder_screen.dart';

class ZakatScreen extends StatelessWidget {
  const ZakatScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const PlaceholderScreen(
      title: 'الزكاة',
      description: 'حاسبة الزكاة تأتي في مرحلة القبلة والأدوات الإسلامية.',
      icon: Icons.calculate_outlined,
    );
  }
}
