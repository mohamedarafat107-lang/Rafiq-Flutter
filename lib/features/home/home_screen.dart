import 'package:flutter/material.dart';

import '../../app/theme/colors.dart';
import '../../app/theme/typography.dart';
import '../settings/settings_screen.dart';

/// الرئيسية الهيكلية للمرحلة الأولى: بطل زمردي/ذهبي واسم Rafiq – رفيق.
/// بطل الصلاة القادمة والعدّاد والمواقيت تأتي في مرحلة المواقيت،
/// فلا تُعرض هنا أرقام أو مواقيت غير حقيقية.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Rafiq – رفيق'),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'الإعدادات',
            onPressed: () =>
                Navigator.of(context).pushNamed(SettingsScreen.routeName),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: const LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [RafiqColors.emeraldSoft, RafiqColors.emeraldDeep],
              ),
              border: Border.all(color: RafiqColors.gold, width: 1.2),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.nightlight_round,
                  size: 52,
                  color: RafiqColors.goldPale,
                ),
                const SizedBox(height: 12),
                Text(
                  'رفيق',
                  style: RafiqTypography.amiri(
                    fontSize: 44,
                    color: RafiqColors.goldPale,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Rafiq – رفيقك في الصلاة والعبادة',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: RafiqColors.creamText,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                'المرحلة الأولى: تأسيس المشروع والهوية والتنقل. '
                'مواقيت الصلاة والأذان في المرحلة التالية، '
                'ثم القرآن والأذكار والقبلة والمسبحة.',
                style: theme.textTheme.bodyMedium,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
