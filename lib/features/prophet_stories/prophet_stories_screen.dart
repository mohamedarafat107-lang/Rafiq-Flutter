import 'package:flutter/material.dart';

import '../../shared/widgets/placeholder_screen.dart';

class ProphetStoriesScreen extends StatelessWidget {
  const ProphetStoriesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const PlaceholderScreen(
      title: 'قصص الأنبياء',
      description: 'قصص الأنبياء الموثّقة تأتي في مرحلة الأدوات.',
      icon: Icons.auto_stories_outlined,
    );
  }
}
