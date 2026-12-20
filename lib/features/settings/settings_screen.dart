import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/rafiq_app.dart';
import '../prayer/prayer_settings_screen.dart';
import 'backup_card.dart';

/// الإعدادات العامة: المظهر، ومدخل إعدادات المواقيت والأذان والويدجت
/// (المرحلة السادسة)، ونسخة البيانات اليدوية الدنيا (مرحلة د).
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  static const String routeName = '/settings';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Column(
              children: [
                const ListTile(
                  leading: Icon(Icons.brightness_6_outlined),
                  title: Text('المظهر'),
                  subtitle: Text('فاتح عاجي أو داكن أخضر عميق'),
                ),
                // RadioGroup هو الأسلوب الحديث؛ groupValue/onChanged
                // على كل RadioListTile مهجورة منذ Flutter 3.35.
                RadioGroup<ThemeMode>(
                  groupValue: mode,
                  onChanged: (v) =>
                      ref.read(themeModeProvider.notifier).state = v!,
                  child: const Column(
                    children: [
                      RadioListTile<ThemeMode>(
                        title: Text('حسب النظام'),
                        value: ThemeMode.system,
                      ),
                      RadioListTile<ThemeMode>(
                        title: Text('فاتح'),
                        value: ThemeMode.light,
                      ),
                      RadioListTile<ThemeMode>(
                        title: Text('داكن'),
                        value: ThemeMode.dark,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              leading: const Icon(Icons.mosque_outlined),
              title: const Text('المواقيت والأذان والويدجت'),
              subtitle: const Text(
                'الموقع، طريقة الحساب، صوت كل صلاة، التنبيهات، ويدجت الشاشة الرئيسية',
              ),
              trailing: const Icon(Icons.chevron_left),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const PrayerSettingsScreen(),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          const BackupCard(),
        ],
      ),
    );
  }
}
