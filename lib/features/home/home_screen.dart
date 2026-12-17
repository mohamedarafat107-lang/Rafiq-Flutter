import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/navigation_provider.dart';
import '../../app/theme/colors.dart';
import '../../app/theme/typography.dart';
import '../../shared/models/prayer_time.dart';
import '../prayer/prayer_logic.dart';
import '../prayer/prayer_providers.dart';
import '../prayer/prayer_screen.dart' show prayerIcon;
import '../settings/settings_screen.dart';
import '../tasbeeh/tasbeeh_screen.dart';
import 'daily_dhikr.dart';

/// الواجهة الرئيسية: ترحيب وتاريخان، بطاقة مواقيت بعدّاد حي وتمييز
/// الصلاة القادمة، ذكر يومي موثّق، ووصول سريع. المواقيت من نظام
/// المرحلة السادسة (موقع المستخدم وإعداداته) لا مدينة ثابتة.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prayersAsync = ref.watch(prayerDaysProvider);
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
      body: LayoutBuilder(
        builder: (context, constraints) {
          final maxWidth = constraints.maxWidth > 640 ? 640.0 : double.infinity;
          return Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  _FadeSlide(
                    index: 0,
                    child: _WelcomeHeader(
                      hijriLabel:
                          prayersAsync.valueOrNull?.todayOrFirst.hijriLabel,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _FadeSlide(
                    index: 1,
                    child: prayersAsync.when(
                      loading: () => const _PrayerCardSkeleton(),
                      error: (_, __) => const _PrayerCardSkeleton(),
                      data: (data) => _PrayerCard(data: data),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _FadeSlide(
                    index: 2,
                    child: _DhikrCard(dhikr: dhikrOfDay(DateTime.now())),
                  ),
                  const SizedBox(height: 16),
                  const _FadeSlide(index: 3, child: _QuickAccess()),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// حركة دخول بسيطة ناعمة، تحترم تقليل الحركة في النظام.
class _FadeSlide extends StatelessWidget {
  const _FadeSlide({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 350 + index * 90),
      curve: Curves.easeOut,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - value)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

class _WelcomeHeader extends StatelessWidget {
  const _WelcomeHeader({this.hijriLabel});

  final String? hijriLabel;

  static const _weekdays = [
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];
  static const _months = [
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final gregorian =
        '${_weekdays[now.weekday - 1]}، ${now.day} ${_months[now.month - 1]} ${now.year}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'أهلاً بك في رفيق',
          style: RafiqTypography.amiri(
            fontSize: 30,
            color: theme.colorScheme.primary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          hijriLabel == null ? gregorian : '$hijriLabel  •  $gregorian',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.75),
          ),
        ),
      ],
    );
  }
}

class _PrayerCardSkeleton extends StatelessWidget {
  const _PrayerCardSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(child: CircularProgressIndicator()),
      ),
    );
  }
}

class _PrayerCard extends StatefulWidget {
  const _PrayerCard({required this.data});

  final PrayerDaysData data;

  @override
  State<_PrayerCard> createState() => _PrayerCardState();
}

class _PrayerCardState extends State<_PrayerCard> {
  Timer? _timer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final data = widget.data;
    final day = data.todayOrFirst;
    final next = nextObligatoryPrayer(data.days, _now);
    final remaining = next?.prayer.time.difference(_now) ?? Duration.zero;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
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
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.location_on_outlined,
                size: 16,
                color: RafiqColors.goldPale,
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  switch (data.source) {
                    PrayerTimesSource.network =>
                      '${day.cityLabel} • مواقيت اليوم',
                    PrayerTimesSource.cache =>
                      '${day.cityLabel} • مواقيت محفوظة (${prayerFailureReason(data.failure)})',
                    PrayerTimesSource.demo =>
                      '${day.cityLabel} • بيانات تجريبية (${prayerFailureReason(data.failure)})',
                  },
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: RafiqColors.creamText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            next == null
                ? 'افتح رفيق متصلاً لتحديث المواقيت'
                : next.isTomorrow
                ? 'الصلاة القادمة: ${next.prayer.name} غدًا'
                : 'الصلاة القادمة: ${next.prayer.name}',
            style: RafiqTypography.amiri(
              fontSize: 26,
              color: RafiqColors.goldPale,
            ),
          ),
          Text(
            next == null ? '' : formatClock(next.prayer.time),
            style: theme.textTheme.titleMedium?.copyWith(
              color: RafiqColors.creamText,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            formatCountdown(remaining),
            style: const TextStyle(
              fontSize: 44,
              fontWeight: FontWeight.w700,
              color: RafiqColors.goldPale,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          Text(
            'الوقت المتبقي',
            style: theme.textTheme.bodySmall?.copyWith(
              color: RafiqColors.creamText,
            ),
          ),
          const SizedBox(height: 16),
          const Divider(color: RafiqColors.gold, height: 1),
          const SizedBox(height: 8),
          for (final prayer in day.prayers)
            _PrayerRow(
              prayer: prayer,
              isNext:
                  next != null &&
                  !next.isTomorrow &&
                  prayer.key == next.prayer.key,
              clock: formatClock(prayer.time),
            ),
          if (day.isDemo) ...[
            const SizedBox(height: 8),
            Text(
              'هذه بيانات تجريبية بسبب ${prayerFailureReason(data.failure)}، '
              'وليست مواقيت فعلية. آخر أذان مجدول لم يُلغَ.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: RafiqColors.goldPale,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PrayerRow extends StatelessWidget {
  const _PrayerRow({
    required this.prayer,
    required this.isNext,
    required this.clock,
  });

  final PrayerTime prayer;
  final bool isNext;
  final String clock;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = isNext ? RafiqColors.goldPale : RafiqColors.creamText;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 3),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: isNext
            ? RafiqColors.gold.withValues(alpha: 0.22)
            : Colors.transparent,
        border: isNext ? Border.all(color: RafiqColors.gold, width: 1) : null,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(prayerIcon(prayer.key), size: 18, color: color),
              const SizedBox(width: 8),
              Text(
                prayer.name,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: color,
                  fontWeight: isNext ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
          Text(
            clock,
            style: theme.textTheme.titleMedium?.copyWith(
              color: color,
              fontWeight: isNext ? FontWeight.w700 : FontWeight.w500,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _DhikrCard extends StatelessWidget {
  const _DhikrCard({required this.dhikr});

  final DailyDhikr dhikr;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.favorite_outline,
                  size: 18,
                  color: theme.colorScheme.secondary,
                ),
                const SizedBox(width: 6),
                Text('ذكر اليوم', style: theme.textTheme.titleSmall),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              dhikr.text,
              textAlign: TextAlign.center,
              style: RafiqTypography.amiri(
                fontSize: 24,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              dhikr.virtue,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 6),
            Text(
              dhikr.source,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickAccess extends ConsumerWidget {
  const _QuickAccess();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = <({IconData icon, String label, VoidCallback onTap})>[
      (
        icon: Icons.menu_book_outlined,
        label: 'القرآن الكريم',
        onTap: () => ref.read(shellTabProvider.notifier).state = 2,
      ),
      (
        icon: Icons.favorite_outline,
        label: 'الأذكار',
        onTap: () => ref.read(shellTabProvider.notifier).state = 3,
      ),
      (
        icon: Icons.explore_outlined,
        label: 'القبلة',
        onTap: () => ref.read(shellTabProvider.notifier).state = 4,
      ),
      (
        icon: Icons.radio_button_checked,
        label: 'السبحة',
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const TasbeehScreen())),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('الوصول السريع', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth < 360 ? 2 : 4;
            return GridView.count(
              crossAxisCount: columns,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: columns == 4 ? 0.92 : 1.5,
              children: [
                for (final item in items)
                  _QuickCard(
                    icon: item.icon,
                    label: item.label,
                    onTap: item.onTap,
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _QuickCard extends StatelessWidget {
  const _QuickCard({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: RafiqColors.emerald,
              child: Icon(icon, size: 24, color: RafiqColors.goldPale),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
