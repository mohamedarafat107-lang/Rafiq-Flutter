import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/navigation_provider.dart';
import '../../app/theme/colors.dart';
import '../../app/theme/typography.dart';
import '../../core/utils/day_rollover.dart';
import '../../shared/models/prayer_time.dart';
import '../prayer/prayer_logic.dart';
import '../prayer/prayer_providers.dart';
import '../prayer/prayer_hero.dart';
import '../ramadan/ramadan_logic.dart';
import '../ramadan/ramadan_providers.dart';
import '../ramadan/ramadan_screen.dart';
import '../settings/settings_screen.dart';
import '../tasbeeh/tasbeeh_screen.dart';
import 'azkar_timeline.dart';
import 'daily_dhikr.dart';

/// الواجهة الرئيسية بروح الويدجت: ترحيب وتاريخان، بطل صورة مسجد
/// تتبدل بحدود مواقيت اليوم وعدّاد حي معزول، الستة في بطاقة واحدة،
/// أذكار اليوم خطاً زمنياً، ذكر يومي موثّق، ووصول سريع. المواقيت
/// من نظام المرحلة السادسة (موقع المستخدم وإعداداته) لا مدينة ثابتة.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with WidgetsBindingObserver {
  /// مؤقّت الثانية الوحيد في الرئيسية (E12): كان في بطاقة المواقيت
  /// وحدها، فبقي التاريخ وذكر اليوم على أمس عبر منتصف الليل. رُفع
  /// هنا بلا مؤقّت إضافي: العدّاد يتحدث كل ثانية من [_now]، والشاشة
  /// لا تُعاد إلا عند تغيّر اليوم فعلاً.
  Timer? _timer;
  final ValueNotifier<DateTime> _now = ValueNotifier(DateTime.now());
  late DateTime _today;

  @override
  void initState() {
    super.initState();
    _today = dateOnly(_now.value);
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      _now.value = DateTime.now();
      _checkDayRollover();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _now.value = DateTime.now();
      _checkDayRollover();
    }
  }

  void _checkDayRollover() {
    final today = dateOnly(_now.value);
    if (sameDate(today, _today)) return;
    setState(() => _today = today);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _now.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
                      today: _today,
                      // هجري اليوم الفعلي فقط: يوم غير مغطى بلا هجري
                      // خير من هجري أمس معروضاً كأنه اليوم.
                      hijriLabel:
                          prayersAsync.valueOrNull?.dayOf(_today)?.hijriLabel,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _FadeSlide(
                    index: 1,
                    child: prayersAsync.when(
                      loading: () => const _PrayerCardSkeleton(),
                      // خطأ صريح لا دوّارة أبدية تَعِد بما لا يأتي.
                      error: (_, __) => const _PrayerMessageCard(
                        'تعذر تحميل المواقيت. تحقق من الاتصال وحاول مرة أخرى.',
                      ),
                      data: (data) =>
                          _PrayerSection(data: data, now: _now, today: _today),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _FadeSlide(index: 2, child: _RamadanEntry(today: _today)),
                  const SizedBox(height: 16),
                  _FadeSlide(
                    index: 3,
                    child: AzkarDayTimeline(
                      // بلا مواقيت يوم تعمل الأقسام بلا تمييز مخمّن.
                      today: prayersAsync.valueOrNull?.dayOf(_today),
                      now: _now,
                      onAllSections: () =>
                          ref.read(shellTabProvider.notifier).state = 3,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _FadeSlide(
                    index: 4,
                    child: _DhikrCard(dhikr: dhikrOfDay(_today)),
                  ),
                  const SizedBox(height: 16),
                  const _FadeSlide(index: 5, child: _QuickAccess()),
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
  const _WelcomeHeader({required this.today, this.hijriLabel});

  final DateTime today;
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
    final now = today;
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
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 52),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [RafiqColors.emeraldSoft, RafiqColors.emeraldDeep],
        ),
        border: Border.all(color: RafiqColors.gold, width: 1.2),
      ),
      child: const Column(
        children: [
          CircularProgressIndicator(color: RafiqColors.goldPale),
          SizedBox(height: 14),
          Text(
            'جارٍ تحميل المواقيت…',
            style: TextStyle(color: RafiqColors.creamText),
          ),
        ],
      ),
    );
  }
}

class _PrayerMessageCard extends StatelessWidget {
  const _PrayerMessageCard(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Text(message, textAlign: TextAlign.center),
      ),
    );
  }
}

/// البطل والستة: يُعاد بناؤهما عند حدّ صلاة/فترة فقط
/// (PrayerBoundaryBuilder)، والعدّاد وحده كل ثانية داخل البطل.
class _PrayerSection extends StatelessWidget {
  const _PrayerSection(
      {required this.data, required this.now, required this.today});

  final PrayerDaysData data;
  final ValueNotifier<DateTime> now;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final day = data.dayOf(today);
    if (day == null) {
      // اليوم الفعلي غير مغطى: لا مواقيت يوم سابق باسم اليوم (E12)،
      // ولا صورة فترة مخمّنة لمواقيت لا نعرفها.
      return const _PrayerMessageCard(
        'مواقيت اليوم غير متاحة بعد. افتح رفيق متصلاً بالإنترنت '
        'مرة واحدة لتحديث المواقيت.',
      );
    }
    return PrayerBoundaryBuilder(
      now: now,
      signatureOf: (current) =>
          prayerMoment(days: data.days, today: day, now: current).signature,
      builder: (context, snapshot) {
        final moment = prayerMoment(days: data.days, today: day, now: snapshot);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PrayerPhotoHero(
              data: data,
              today: day,
              moment: moment,
              now: now,
              notes: [
                if (data.source == PrayerTimesSource.demo)
                  'هذه بيانات تجريبية بسبب ${prayerFailureReason(data.failure)}، '
                      'وليست مواقيت فعلية. آخر أذان مجدول لم يُلغَ.',
                if (cacheFailureNote(data) case final note?) note,
              ],
            ),
            const SizedBox(height: 12),
            SixPrayersCard(today: day, moment: moment),
          ],
        );
      },
    );
  }
}

class _DhikrCard extends StatelessWidget {
  const _DhikrCard({required this.dhikr});

  final DailyDhikr dhikr;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // زمردي في الحالين كما في المعاينة: ذكر اليوم الموثّق بمصدره
    // ورقمه، بلا نص جديد.
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [RafiqColors.emerald, RafiqColors.emeraldDeep],
        ),
        border: Border.all(color: RafiqColors.gold, width: 1),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.favorite_outline,
                  size: 18,
                  color: RafiqColors.goldPale,
                ),
                const SizedBox(width: 6),
                Text(
                  'ذكر اليوم',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: RafiqColors.goldPale,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              dhikr.text,
              textAlign: TextAlign.center,
              style: RafiqTypography.amiri(
                fontSize: 24,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              dhikr.virtue,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: RafiqColors.creamText,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              dhikr.source,
              style: theme.textTheme.bodySmall?.copyWith(
                color: RafiqColors.goldPale,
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
        label: 'القرآن',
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
            final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
            // أربعة في صف كالمعاينة ما اتسع العرض والخط؛ ضيق أو
            // خط كبير ← اثنان، والارتفاع يتبع الخط لا نسبة تقصّه.
            final columns =
                constraints.maxWidth >= 300 && scale <= 1.15 ? 4 : 2;
            return GridView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                mainAxisExtent: 92 + 26 * (scale - 1).clamp(0, 1.5),
              ),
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


/// مدخل رمضان الصريح في الرئيسية: قسم بعنوانه يصل إليه المستخدم
/// مباشرة، لا بطاقة مدفونة. العدّاد حسابي معلن، والضبط من مزوّده.
class _RamadanEntry extends ConsumerWidget {
  const _RamadanEntry({required this.today});
  final DateTime today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offset = ref.watch(ramadanOffsetProvider).valueOrNull ?? 0;
    final status = ramadanStatus(today, offsetDays: offset);
    final subtitle = status.phase == RamadanPhase.during
        ? '${status.ramadanDay} رمضان — الإفطار والختمة والإمساكية'
        : 'باقي ${status.daysUntilStart} يوماً حسابياً — ليست غرة رسمية';
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        leading: const Icon(Icons.nightlight_round, color: RafiqColors.gold),
        title: const Text('رمضان'),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_left),
        onTap: () =>
            Navigator.of(context).pushNamed(RamadanScreen.routeName),
      ),
    );
  }
}
