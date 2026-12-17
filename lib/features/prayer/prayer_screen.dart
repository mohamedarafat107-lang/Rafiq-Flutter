import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/colors.dart';
import '../../app/theme/typography.dart';
import '../../core/notifications/widget_service.dart';
import '../../shared/models/prayer_time.dart';
import 'prayer_logic.dart';
import 'prayer_models.dart';
import 'prayer_providers.dart';
import 'prayer_settings_screen.dart';

/// شاشة الصلاة الفعلية (المرحلة السادسة): صلاة قادمة وعدّاد بالثانية،
/// مواقيت اليوم الستة، تنقّل بين الأيام، تقويم شهر بهجري وميلادي،
/// ومدخل إعدادات الموقع والطريقة والمذهب والفروق والأذان والويدجت.
class PrayerScreen extends ConsumerStatefulWidget {
  const PrayerScreen({super.key});

  @override
  ConsumerState<PrayerScreen> createState() => _PrayerScreenState();
}

class _PrayerScreenState extends ConsumerState<PrayerScreen> {
  late DateTime _selectedDate;
  late DateTime _visibleMonth;
  Timer? _timer;
  final ValueNotifier<DateTime> _now = ValueNotifier(DateTime.now());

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
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedDate = DateTime(now.year, now.month, now.day);
    _visibleMonth = DateTime(now.year, now.month);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted)
        _now.value = DateTime.now(); // يعيد بناء العدّاد فقط لا الشاشة
    });
    // تحديث صامت لإحداثيات GPS إن تحرك المستخدم (دون طلب إذن مفاجئ).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(prayerSettingsProvider.notifier).refreshGpsIfNeeded();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _now.dispose();
    super.dispose();
  }

  String _dateLabel(DateTime date) =>
      '${_weekdays[date.weekday - 1]}، ${date.day} ${_months[date.month - 1]} ${date.year}';

  bool get _selectedIsToday {
    final now = DateTime.now();
    return _selectedDate.year == now.year &&
        _selectedDate.month == now.month &&
        _selectedDate.day == now.day;
  }

  void _moveDay(int delta) {
    setState(() {
      _selectedDate = _selectedDate.add(Duration(days: delta));
      _visibleMonth = DateTime(_selectedDate.year, _selectedDate.month);
    });
  }

  void _moveMonth(int delta) {
    setState(() {
      _visibleMonth = DateTime(_visibleMonth.year, _visibleMonth.month + delta);
    });
  }

  @override
  Widget build(BuildContext context) {
    final daysAsync = ref.watch(prayerDaysProvider);
    final monthAsync = ref.watch(
      prayerMonthProvider((
        year: _visibleMonth.year,
        month: _visibleMonth.month,
      )),
    );
    // المزامنة تعمل من الهيكل أيضاً؛ مراقبتها هنا تُظهر نتيجتها عند الحاجة.
    ref.watch(prayerSyncProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('الصلاة'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'تحديث المواقيت',
            onPressed: () {
              ref.invalidate(prayerDaysProvider);
              ref.invalidate(
                prayerMonthProvider((
                  year: _visibleMonth.year,
                  month: _visibleMonth.month,
                )),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'إعدادات المواقيت والأذان',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const PrayerSettingsScreen()),
            ),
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
                  daysAsync.when(
                    loading: () => const _LoadingCard(),
                    error: (_, __) => const _ErrorCard(),
                    data: (data) => ValueListenableBuilder<DateTime>(
                      valueListenable: _now,
                      builder: (_, now, __) => _NextPrayerHero(
                        data: data,
                        now: now,
                        dateLabel: _dateLabel(now),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _DayNavigation(
                    label: _dateLabel(_selectedDate),
                    isToday: _selectedIsToday,
                    onPrevious: () => _moveDay(-1),
                    onNext: () => _moveDay(1),
                    onToday: () {
                      final now = DateTime.now();
                      setState(() {
                        _selectedDate = DateTime(now.year, now.month, now.day);
                        _visibleMonth = DateTime(now.year, now.month);
                      });
                    },
                  ),
                  const SizedBox(height: 8),
                  monthAsync.when(
                    loading: () => const _LoadingCard(),
                    error: (_, __) => const _ErrorCard(),
                    data: (monthData) {
                      final selected = monthData.dayOf(_selectedDate);
                      if (selected == null) {
                        return const Card(
                          child: Padding(
                            padding: EdgeInsets.all(20),
                            child: Text(
                              'مواقيت هذا اليوم غير متاحة دون اتصال. '
                              'اتصل بالإنترنت مرة واحدة لتُحفظ مواقيت الشهر.',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        );
                      }
                      return ValueListenableBuilder<DateTime>(
                        valueListenable: _now,
                        builder: (_, now, __) => _DayTimesCard(
                          day: selected,
                          now: now,
                          isToday: _selectedIsToday,
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  _MonthCalendar(
                    visibleMonth: _visibleMonth,
                    monthLabel:
                        '${_months[_visibleMonth.month - 1]} ${_visibleMonth.year}',
                    selectedDate: _selectedDate,
                    monthData: monthAsync.valueOrNull,
                    onPreviousMonth: () => _moveMonth(-1),
                    onNextMonth: () => _moveMonth(1),
                    onSelectDay: (date) => setState(() => _selectedDate = date),
                  ),
                  const SizedBox(height: 16),
                  Card(
                    child: Column(
                      children: [
                        ListTile(
                          leading: const Icon(Icons.tune),
                          title: const Text('إعدادات المواقيت والأذان'),
                          subtitle: const Text(
                            'الموقع، طريقة الحساب، المذهب، الفروق، صوت كل صلاة',
                          ),
                          trailing: const Icon(Icons.chevron_left),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const PrayerSettingsScreen(),
                            ),
                          ),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.widgets_outlined),
                          title: const Text('ويدجت الصلاة على الشاشة الرئيسية'),
                          subtitle: const Text(
                            'الصلاة القادمة والمتبقي ومواقيت اليوم دون فتح التطبيق',
                          ),
                          trailing: const Icon(Icons.add),
                          onTap: () async {
                            final messenger = ScaffoldMessenger.of(context);
                            final requested = await PrayerWidgetService.instance
                                .requestPin();
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  requested
                                      ? 'إن ظهرت نافذة الإضافة أكّدها، وسيظهر ويدجت رفيق على شاشتك'
                                      : 'مشغّل هاتفك لا يدعم الإضافة من هنا: اضغط مطولاً على الشاشة الرئيسية ← الويدجتات ← رفيق',
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _LoadingCard extends StatelessWidget {
  const _LoadingCard();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 40),
        child: Center(child: CircularProgressIndicator()),
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(20),
        child: Text(
          'تعذر تحميل المواقيت. تحقق من الاتصال وحاول التحديث.',
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

/// بطاقة الصلاة القادمة بعدّاد حي، بهوية رفيق الزمردية والذهبية.
class _NextPrayerHero extends StatelessWidget {
  const _NextPrayerHero({
    required this.data,
    required this.now,
    required this.dateLabel,
  });

  final PrayerDaysData data;
  final DateTime now;
  final String dateLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final today = data.todayOrFirst;
    final next = nextObligatoryPrayer(data.days, now);
    final remaining = next?.prayer.time.difference(now);

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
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
                      '${today.cityLabel} • مواقيت اليوم',
                    PrayerTimesSource.cache =>
                      '${today.cityLabel} • مواقيت محفوظة (${prayerFailureReason(data.failure)})',
                    PrayerTimesSource.demo =>
                      '${today.cityLabel} • بيانات تجريبية (${prayerFailureReason(data.failure)})',
                  },
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: RafiqColors.creamText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            today.hijriLabel == null
                ? dateLabel
                : '${today.hijriLabel}  •  $dateLabel',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: RafiqColors.creamText,
            ),
          ),
          const SizedBox(height: 12),
          if (next == null)
            Text(
              'افتح رفيق متصلاً بالإنترنت لتحديث المواقيت القادمة',
              textAlign: TextAlign.center,
              style: RafiqTypography.amiri(
                fontSize: 22,
                color: RafiqColors.goldPale,
              ),
            )
          else ...[
            Text(
              next.isTomorrow
                  ? 'الصلاة القادمة: ${next.prayer.name} غدًا'
                  : 'الصلاة القادمة: ${next.prayer.name}',
              style: RafiqTypography.amiri(
                fontSize: 28,
                color: RafiqColors.goldPale,
              ),
            ),
            Text(
              formatClock(next.prayer.time),
              style: theme.textTheme.titleMedium?.copyWith(
                color: RafiqColors.creamText,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              formatCountdown(remaining ?? Duration.zero),
              style: const TextStyle(
                fontSize: 46,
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
          ],
          if (data.source == PrayerTimesSource.demo) ...[
            const SizedBox(height: 10),
            Text(
              'هذه بيانات تجريبية بسبب ${prayerFailureReason(data.failure)} '
              'ولا توجد مواقيت محفوظة لهذا الموقع بعد، وليست مواقيت فعلية '
              'ولن يُجدول منها أذان. آخر أذان مجدول لم يُلغَ.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: RafiqColors.goldPale,
              ),
            ),
          ],
          if (data.source == PrayerTimesSource.cache) ...[
            const SizedBox(height: 10),
            Text(
              'مواقيت محفوظة لنفس الموقع والإعدادات، لأن التحديث تعذر '
              'بسبب ${prayerFailureReason(data.failure)}.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: RafiqColors.creamText,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DayNavigation extends StatelessWidget {
  const _DayNavigation({
    required this.label,
    required this.isToday,
    required this.onPrevious,
    required this.onNext,
    required this.onToday,
  });

  final String label;
  final bool isToday;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onToday;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton(
          icon: const Icon(Icons.chevron_right),
          tooltip: 'اليوم السابق',
          onPressed: onPrevious,
        ),
        Expanded(
          child: Column(
            children: [
              Text(
                label,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (!isToday)
                TextButton(
                  onPressed: onToday,
                  child: const Text('العودة لليوم'),
                ),
            ],
          ),
        ),
        IconButton(
          icon: const Icon(Icons.chevron_left),
          tooltip: 'اليوم التالي',
          onPressed: onNext,
        ),
      ],
    );
  }
}

IconData prayerIcon(PrayerKey key) {
  switch (key) {
    case PrayerKey.fajr:
      return Icons.nightlight_outlined;
    case PrayerKey.sunrise:
      return Icons.wb_sunny_outlined;
    case PrayerKey.dhuhr:
      return Icons.light_mode_outlined;
    case PrayerKey.asr:
      return Icons.wb_cloudy_outlined;
    case PrayerKey.maghrib:
      return Icons.wb_twilight_outlined;
    case PrayerKey.isha:
      return Icons.dark_mode_outlined;
  }
}

/// مواقيت يوم محدد الستة، مع تمييز القادمة إن كان اليوم.
class _DayTimesCard extends StatelessWidget {
  const _DayTimesCard({
    required this.day,
    required this.now,
    required this.isToday,
  });

  final DayPrayers day;
  final DateTime now;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    PrayerKey? nextKey;
    if (isToday) {
      for (final prayer in day.prayers) {
        if (prayer.key.isObligatory && prayer.time.isAfter(now)) {
          nextKey = prayer.key;
          break;
        }
      }
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  isToday ? 'مواقيت اليوم' : 'مواقيت هذا اليوم',
                  style: theme.textTheme.titleMedium,
                ),
                if (day.hijriLabel != null)
                  Text(day.hijriLabel!, style: theme.textTheme.bodySmall),
              ],
            ),
            const SizedBox(height: 6),
            for (final prayer in day.prayers)
              Container(
                margin: const EdgeInsets.symmetric(vertical: 3),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  color: prayer.key == nextKey
                      ? RafiqColors.gold.withValues(alpha: 0.18)
                      : Colors.transparent,
                  border: prayer.key == nextKey
                      ? Border.all(color: RafiqColors.gold)
                      : null,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(
                          prayerIcon(prayer.key),
                          size: 20,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          prayer.name,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: prayer.key == nextKey
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                        if (prayer.key == nextKey) ...[
                          const SizedBox(width: 8),
                          Text(
                            'القادمة',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.secondary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ],
                    ),
                    Text(
                      formatClock(prayer.time),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: prayer.key == nextKey
                            ? FontWeight.w700
                            : FontWeight.w500,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            if (day.isDemo)
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 4),
                child: Text(
                  'بيانات تجريبية — ليست مواقيت فعلية.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// تقويم شهر: ميلادي كبير وهجري صغير في كل خلية، والأسبوع يبدأ السبت.
class _MonthCalendar extends StatelessWidget {
  const _MonthCalendar({
    required this.visibleMonth,
    required this.monthLabel,
    required this.selectedDate,
    required this.monthData,
    required this.onPreviousMonth,
    required this.onNextMonth,
    required this.onSelectDay,
  });

  final DateTime visibleMonth;
  final String monthLabel;
  final DateTime selectedDate;
  final PrayerDaysData? monthData;
  final VoidCallback onPreviousMonth;
  final VoidCallback onNextMonth;
  final ValueChanged<DateTime> onSelectDay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final firstDay = DateTime(visibleMonth.year, visibleMonth.month, 1);
    final daysInMonth = DateTime(
      visibleMonth.year,
      visibleMonth.month + 1,
      0,
    ).day;
    // السبت أول الأسبوع: weekday السبت=6 في Dart (الاثنين=1).
    final leadingBlanks = (firstDay.weekday + 1) % 7;
    final now = DateTime.now();

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 14),
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_right),
                  tooltip: 'الشهر السابق',
                  onPressed: onPreviousMonth,
                ),
                Expanded(
                  child: Text(
                    'تقويم $monthLabel',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_left),
                  tooltip: 'الشهر التالي',
                  onPressed: onNextMonth,
                ),
              ],
            ),
            const Row(
              children: [
                _WeekdayLabel('السبت'),
                _WeekdayLabel('الأحد'),
                _WeekdayLabel('الاثنين'),
                _WeekdayLabel('الثلاثاء'),
                _WeekdayLabel('الأربعاء'),
                _WeekdayLabel('الخميس'),
                _WeekdayLabel('الجمعة'),
              ],
            ),
            const SizedBox(height: 4),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                mainAxisSpacing: 4,
                crossAxisSpacing: 4,
                childAspectRatio: 0.85,
              ),
              itemCount: leadingBlanks + daysInMonth,
              itemBuilder: (context, index) {
                if (index < leadingBlanks) return const SizedBox.shrink();
                final dayNumber = index - leadingBlanks + 1;
                final date = DateTime(
                  visibleMonth.year,
                  visibleMonth.month,
                  dayNumber,
                );
                final isSelected =
                    date.year == selectedDate.year &&
                    date.month == selectedDate.month &&
                    date.day == selectedDate.day;
                final isToday =
                    date.year == now.year &&
                    date.month == now.month &&
                    date.day == now.day;
                final hijriDay = monthData?.dayOf(date)?.hijriDay;
                return InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => onSelectDay(date),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      color: isSelected
                          ? RafiqColors.emerald
                          : Colors.transparent,
                      border: isToday && !isSelected
                          ? Border.all(color: RafiqColors.gold, width: 1.4)
                          : null,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '$dayNumber',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: isSelected ? Colors.white : null,
                            fontWeight: isToday
                                ? FontWeight.w800
                                : FontWeight.w500,
                          ),
                        ),
                        if (hijriDay != null)
                          Text(
                            '$hijriDay هـ',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 10,
                              color: isSelected
                                  ? RafiqColors.goldPale
                                  : theme.colorScheme.onSurface.withValues(
                                      alpha: 0.6,
                                    ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _WeekdayLabel extends StatelessWidget {
  const _WeekdayLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700),
      ),
    );
  }
}
