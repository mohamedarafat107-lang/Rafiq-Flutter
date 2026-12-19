import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/colors.dart';
import '../../app/theme/typography.dart';
import 'azkar_data.dart';
import 'azkar_models.dart';
import 'azkar_providers.dart';
import 'azkar_session_screen.dart';
import 'custom_list_screen.dart';

/// الشاشة الرئيسية للأذكار (المرحلة الرابعة):
/// أقسام مضمّنة دون إنترنت، مفضلة، قائمة مخصصة، سجل إكمال،
/// حجم خط، وإعداد تذكيرات الصباح والمساء.
class AzkarScreen extends ConsumerWidget {
  const AzkarScreen({super.key});

  static IconData iconFor(String name) {
    switch (name) {
      case 'sunrise':
        return Icons.wb_twilight_outlined;
      case 'sunset':
        return Icons.nights_stay_outlined;
      case 'prayer':
        return Icons.mosque_outlined;
      case 'moon':
        return Icons.bedtime_outlined;
      case 'alarm':
        return Icons.alarm_outlined;
      case 'home':
        return Icons.home_outlined;
      case 'mosque':
        return Icons.mosque;
      case 'food':
        return Icons.restaurant_outlined;
      case 'travel':
        return Icons.flight_takeoff_outlined;
      case 'dua':
        return Icons.volunteer_activism_outlined;
      case 'shield':
        return Icons.shield_outlined;
      default:
        return Icons.favorite_outline;
    }
  }

  void _openSession(
    BuildContext context, {
    required String sessionId,
    required String title,
    required List<DhikrItem> items,
  }) {
    if (items.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AzkarSessionScreen(
          sessionId: sessionId,
          title: title,
          items: items,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final favorites = ref.watch(azkarFavoritesProvider);
    final custom = ref.watch(azkarCustomListProvider);
    final progress = ref.watch(azkarProgressProvider);
    final history = ref.watch(azkarHistoryProvider);
    final historyNotifier = ref.read(azkarHistoryProvider.notifier);
    final fontSize = ref.watch(azkarFontSizeProvider);
    final favoriteItems =
        favorites.map(dhikrById).whereType<DhikrItem>().toList();

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            Text(
              'الأذكار والأدعية',
              style: RafiqTypography.amiri(
                fontSize: 34,
                color: theme.colorScheme.onSurface,
              ),
            ),
            Text(
              'حصن المسلم — نصوص موثّقة بمصدرها، تعمل دون إنترنت',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            _TodayCard(
              completedToday: historyNotifier.completedTodayCount,
              totalCompletions: history.length,
            ),
            const SizedBox(height: 20),
            _sectionTitle(theme, 'الأقسام'),
            const SizedBox(height: 10),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 1.25,
              ),
              itemCount: azkarCategories.length,
              itemBuilder: (context, index) {
                final category = azkarCategories[index];
                final saved = progress[category.id];
                final doneToday = historyNotifier.completedToday(category.id);
                return _CategoryCard(
                  category: category,
                  inProgress: saved != null,
                  doneToday: doneToday,
                  onTap: () => _openSession(
                    context,
                    sessionId: category.id,
                    title: category.title,
                    items: category.items,
                  ),
                );
              },
            ),
            const SizedBox(height: 24),
            _sectionTitle(theme, 'المفضلة'),
            const SizedBox(height: 10),
            if (favoriteItems.isEmpty)
              const _EmptyHint(
                icon: Icons.favorite_border,
                text:
                    'لا أذكار مفضلة بعد. اضغط قلب أي ذكر أثناء القراءة ليظهر هنا.',
              )
            else
              Card(
                child: ListTile(
                  leading: const Icon(
                    Icons.favorite,
                    color: RafiqColors.gold,
                  ),
                  title: Text('أذكاري المفضلة (${favoriteItems.length})'),
                  subtitle: const Text('اقرأها بعدّاد واحد متصل'),
                  trailing: const Icon(Icons.arrow_back_ios, size: 16),
                  onTap: () => _openSession(
                    context,
                    sessionId: 'favorites',
                    title: 'المفضلة',
                    items: favoriteItems,
                  ),
                ),
              ),
            const SizedBox(height: 24),
            _sectionTitle(theme, 'قائمتي المخصصة'),
            const SizedBox(height: 10),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(
                      Icons.playlist_add_check_outlined,
                      color: RafiqColors.gold,
                    ),
                    title: Text(
                      custom.ids.isEmpty
                          ? 'أنشئ قائمتك الخاصة'
                          : '${custom.name} (${custom.ids.length} ذكر)',
                    ),
                    subtitle: Text(
                      custom.ids.isEmpty
                          ? 'اختر أذكارك من كل الأقسام في قائمة واحدة'
                          : 'اضغط للقراءة بعدّاد متصل',
                    ),
                    trailing: const Icon(Icons.arrow_back_ios, size: 16),
                    onTap: custom.ids.isEmpty
                        ? () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const CustomListScreen(),
                              ),
                            )
                        : () => _openSession(
                              context,
                              sessionId: 'custom',
                              title: custom.name,
                              items: custom.items,
                            ),
                  ),
                  if (custom.ids.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Row(
                        children: [
                          TextButton.icon(
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const CustomListScreen(),
                              ),
                            ),
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            label: const Text('تعديل القائمة'),
                          ),
                          TextButton.icon(
                            onPressed: () async {
                              await ref
                                  .read(azkarCustomListProvider.notifier)
                                  .clear();
                              await ref
                                  .read(azkarProgressProvider.notifier)
                                  .clear('custom');
                            },
                            icon: const Icon(Icons.delete_outline, size: 18),
                            label: const Text('حذفها'),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            _sectionTitle(theme, 'سجل الإكمال'),
            const SizedBox(height: 10),
            if (history.isEmpty)
              const _EmptyHint(
                icon: Icons.history_outlined,
                text: 'لم تكمل قسماً بعد. أكمل أي قسم وسيظهر هنا بتاريخه.',
              )
            else
              Card(
                child: Column(
                  children: [
                    for (final record in history.take(7))
                      ListTile(
                        dense: true,
                        leading: const Icon(
                          Icons.check_circle_outline,
                          color: RafiqColors.emerald,
                        ),
                        title: Text(record.categoryTitle),
                        trailing: Text(
                          _formatDate(record.completedAt),
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    if (history.length > 7)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          'و${history.length - 7} إكمالاً أقدم محفوظاً',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 24),
            _sectionTitle(theme, 'حجم خط الأذكار'),
            const SizedBox(height: 10),
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Column(
                  children: [
                    Text(
                      'سُبْحَانَ اللَّهِ وَبِحَمْدِهِ',
                      textAlign: TextAlign.center,
                      style: RafiqTypography.amiri(
                        fontSize: fontSize,
                        fontWeight: FontWeight.w500,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    Slider(
                      value: fontSize,
                      min: AzkarFontSizeNotifier.min,
                      max: AzkarFontSizeNotifier.max,
                      divisions: 11,
                      activeColor: RafiqColors.emerald,
                      label: fontSize.round().toString(),
                      onChanged: (value) =>
                          ref.read(azkarFontSizeProvider.notifier).set(value),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            _sectionTitle(theme, 'تذكيرات الأذكار'),
            const SizedBox(height: 10),
            const _RemindersCard(),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(ThemeData theme, String title) {
    return Text(
      title,
      style: theme.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w800,
      ),
    );
  }

  String _formatDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return '$day/$month/${date.year} — $hour:$minute';
  }
}

class _TodayCard extends StatelessWidget {
  const _TodayCard({
    required this.completedToday,
    required this.totalCompletions,
  });

  final int completedToday;
  final int totalCompletions;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [RafiqColors.emeraldSoft, RafiqColors.emeraldDeep],
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.auto_awesome_outlined,
            color: RafiqColors.goldPale,
            size: 34,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  completedToday == 0
                      ? 'ابدأ ذكرك اليوم'
                      : 'أكملت اليوم $completedToday قسم',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  '﴿فَاذْكُرُونِي أَذْكُرْكُمْ وَاشْكُرُوا لِي وَلَا تَكْفُرُونِ﴾ — البقرة 152',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.88),
                    height: 1.6,
                  ),
                ),
                if (totalCompletions > 0)
                  Text(
                    'إجمالي مرات الإكمال: $totalCompletions',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.75),
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({
    required this.category,
    required this.inProgress,
    required this.doneToday,
    required this.onTap,
  });

  final AzkarCategory category;
  final bool inProgress;
  final bool doneToday;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: RafiqColors.emerald.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      AzkarScreen.iconFor(category.iconName),
                      color: RafiqColors.emerald,
                    ),
                  ),
                  if (doneToday)
                    const Icon(
                      Icons.check_circle,
                      color: RafiqColors.gold,
                      size: 20,
                    )
                  else if (inProgress)
                    const Icon(
                      Icons.play_circle_outline,
                      color: RafiqColors.gold,
                      size: 20,
                    ),
                ],
              ),
              const Spacer(),
              Text(
                category.title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                category.subtitle,
                style: theme.textTheme.bodySmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                '${category.items.length} ذكر'
                '${doneToday ? ' — أُكمل اليوم ✓' : inProgress ? ' — أكمل من حيث وقفت' : ''}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: RafiqColors.gold,
                  fontWeight: FontWeight.w700,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(icon, color: RafiqColors.gold),
            const SizedBox(width: 12),
            Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
          ],
        ),
      ),
    );
  }
}

/// إعدادات التذكير: مفعّلة فعلياً منذ المرحلة السادسة؛ أي تغيير يعيد
/// جدولة الإشعارات تلقائياً عبر prayerSyncProvider.
class _RemindersCard extends ConsumerWidget {
  const _RemindersCard();

  Future<void> _pickTime(
    BuildContext context,
    WidgetRef ref, {
    required bool morning,
  }) async {
    final settings = ref.read(azkarRemindersProvider);
    final initial = morning
        ? TimeOfDay(hour: settings.morningHour, minute: settings.morningMinute)
        : TimeOfDay(
            hour: settings.eveningHour,
            minute: settings.eveningMinute,
          );
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null) return;
    // على الحالة بعد التحميل، لا لقطة ما قبل منتقي الوقت.
    await ref.read(azkarRemindersProvider.notifier).update(
          (current) => morning
              ? current.copyWith(
                  morningHour: picked.hour,
                  morningMinute: picked.minute,
                )
              : current.copyWith(
                  eveningHour: picked.hour,
                  eveningMinute: picked.minute,
                ),
        );
  }

  String _timeLabel(BuildContext context, int hour, int minute) {
    return TimeOfDay(hour: hour, minute: minute).format(context);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final settings = ref.watch(azkarRemindersProvider);
    final notifier = ref.read(azkarRemindersProvider.notifier);

    return Card(
      child: Column(
        children: [
          SwitchListTile(
            secondary: const Icon(Icons.wb_twilight_outlined),
            title: const Text('تذكير أذكار الصباح'),
            subtitle: Text(
              _timeLabel(context, settings.morningHour, settings.morningMinute),
            ),
            value: settings.morningEnabled,
            activeThumbColor: RafiqColors.emerald,
            onChanged: (value) =>
                notifier.update((c) => c.copyWith(morningEnabled: value)),
          ),
          if (settings.morningEnabled)
            ListTile(
              dense: true,
              leading: const SizedBox(width: 40),
              title: const Text('وقت التذكير الصباحي'),
              trailing: Text(
                _timeLabel(
                  context,
                  settings.morningHour,
                  settings.morningMinute,
                ),
              ),
              onTap: () => _pickTime(context, ref, morning: true),
            ),
          const Divider(height: 1),
          SwitchListTile(
            secondary: const Icon(Icons.nights_stay_outlined),
            title: const Text('تذكير أذكار المساء'),
            subtitle: Text(
              _timeLabel(context, settings.eveningHour, settings.eveningMinute),
            ),
            value: settings.eveningEnabled,
            activeThumbColor: RafiqColors.emerald,
            onChanged: (value) =>
                notifier.update((c) => c.copyWith(eveningEnabled: value)),
          ),
          if (settings.eveningEnabled)
            ListTile(
              dense: true,
              leading: const SizedBox(width: 40),
              title: const Text('وقت التذكير المسائي'),
              trailing: Text(
                _timeLabel(
                  context,
                  settings.eveningHour,
                  settings.eveningMinute,
                ),
              ),
              onTap: () => _pickTime(context, ref, morning: false),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
            child: Text(
              'التذكير مفعّل فعلياً بالأوقات المحفوظة، ويُعاد جدولته عند كل فتح للتطبيق. تأكد من إذن الإشعارات في إعدادات المواقيت والأذان.',
              style: theme.textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}
