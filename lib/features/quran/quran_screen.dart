import 'package:flutter/material.dart';

import '../../shared/widgets/placeholder_screen.dart';

class QuranScreen extends StatelessWidget {
  const QuranScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const PlaceholderScreen(
      title: 'القرآن',
      description: 'المصحف والقارئ وأكمل من حيث توقفت تأتي في مرحلة القرآن الكريم.',
      icon: Icons.menu_book_outlined,
    );
  }
}
