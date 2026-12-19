import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/colors.dart';
import '../../core/audio/bead_sound.dart';
import '../../app/theme/typography.dart';
import 'tasbeeh_models.dart';
import 'tasbeeh_providers.dart';

/// شاشة السبحة (المرحلة الخامسة):
/// عدّاد كبير بيد واحدة، جلسات متعددة مستقلة محفوظة (أذكار جاهزة +
/// ذكر مخصص)، أهداف 33/100/1000/مخصص، سجل يومي وأسبوعي،
/// اهتزاز وصوت اختياريان محفوظان، وتصفير بتأكيد.
///
/// الاهتزاز بمدمج Flutter، والصوت حبة مسبحة أصلية خفيفة عبر
/// `BeadSound` (البناء ب): نقرة نظام `SystemSound` لم تكن تُسمع على
/// سامسونج إن أُقفلت أصوات اللمس. لا مكتبة ولا إذن، واختياري يحترم
/// الصامت والاهتزاز.
class TasbeehScreen extends ConsumerWidget {
  const TasbeehScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final state = ref.watch(tasbeehProvider);
    final notifier = ref.read(tasbeehProvider.notifier);
    final active = state.active;
    final now = DateTime.now();

    return Scaffold(
      appBar: AppBar(title: const Text('السبحة')),
      body: SafeArea(
        child: state.loadFailed
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'تعذّر تحميل سبحتك المحفوظة، فلم نبدأ من الصفر ولم '
                    'نلمس بياناتك. أغلق التطبيق وافتحه مجدداً، وإن '
                    'تكرر ذلك أخبرنا.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge,
                  ),
                ),
              )
            : !state.loaded || active == null
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    children: [
                      _SessionChips(
                        state: state,
                        onSelect: notifier.selectSession,
                        onAddCustom: () => _addCustomDialog(context, notifier),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        active.dhikrText,
                        textAlign: TextAlign.center,
                        style: RafiqTypography.amiri(
                          fontSize: 32,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 16),
                      _CounterButton(
                        session: active,
                        onTap: () => _onCount(context, state, notifier),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        active.goalReached
                            ? 'أكملت الهدف ${active.goal} — تقبّل الله. '
                                'واصل العدّ أو صفّر لبدء جولة جديدة.'
                            : 'المتبقّي للهدف: ${active.remaining}',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: active.goalReached ? RafiqColors.gold : null,
                          fontWeight:
                              active.goalReached ? FontWeight.w700 : null,
                        ),
                      ),
                      const SizedBox(height: 20),
                      _GoalSelector(
                        session: active,
                        onGoal: notifier.setGoal,
                        onCustomGoal: () =>
                            _customGoalDialog(context, notifier),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          OutlinedButton.icon(
                            onPressed: active.count == 0
                                ? null
                                : () => _confirmReset(context, notifier),
                            icon: const Icon(Icons.restart_alt),
                            label: const Text('تصفير العدّاد'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      _StatsCard(state: state, now: now),
                      const SizedBox(height: 12),
                      _SessionsCard(state: state, notifier: notifier),
                      const SizedBox(height: 12),
                      _SettingsCard(state: state, notifier: notifier),
                    ],
                  ),
      ),
    );
  }

  void _onCount(
    BuildContext context,
    TasbeehState state,
    TasbeehNotifier notifier,
  ) {
    final reachedGoal = notifier.increment();
    if (state.hapticsEnabled) {
      if (reachedGoal) {
        HapticFeedback.heavyImpact();
      } else {
        HapticFeedback.selectionClick();
      }
    }
    if (state.soundEnabled) {
      // حبة هادئة لكل عدّة، وحبتان عند الهدف؛ الجانب الأصلي يرفض
      // الصامت والاهتزاز، وفشل الصوت لا يعطّل العدّ.
      if (reachedGoal) {
        BeadSound.playGoal();
      } else {
        BeadSound.playBead();
      }
    }
    if (reachedGoal) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('تقبّل الله — أكملت الهدف.'),
          action: SnackBarAction(
            label: 'جولة جديدة',
            onPressed: notifier.resetCount,
          ),
        ),
      );
    }
  }

  Future<void> _confirmReset(
    BuildContext context,
    TasbeehNotifier notifier,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تصفير العدّاد؟'),
        content: const Text(
          'سيعود عدّاد الجولة الحالية إلى صفر. '
          'إجمالي الذكر والسجل اليومي لن يتأثرا.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('تصفير'),
          ),
        ],
      ),
    );
    if (confirmed == true) notifier.resetCount();
  }

  Future<void> _addCustomDialog(
    BuildContext context,
    TasbeehNotifier notifier,
  ) async {
    final controller = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('ذكر مخصص'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'اكتب الذكر الذي تريد تسبيحه',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: const Text('إضافة'),
          ),
        ],
      ),
    );
    if (text != null && text.isNotEmpty) {
      notifier.addCustomSession(text);
    }
  }

  Future<void> _customGoalDialog(
    BuildContext context,
    TasbeehNotifier notifier,
  ) async {
    final controller = TextEditingController();
    final goal = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('هدف مخصص'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(hintText: 'مثال: 500'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(context).pop(int.tryParse(controller.text.trim())),
            child: const Text('تعيين'),
          ),
        ],
      ),
    );
    if (goal != null && goal > 0) notifier.setGoal(goal);
  }
}

// ------------------------------------------------------------ زر العدّاد
class _CounterButton extends StatelessWidget {
  const _CounterButton({required this.session, required this.onTap});

  final TasbeehSession session;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Center(
      child: Semantics(
        button: true,
        label: 'عدّاد التسبيح، الحالي ${session.count} من ${session.goal}',
        child: Material(
          color: isDark ? RafiqColors.nightCard : RafiqColors.ivoryCard,
          shape: const CircleBorder(
            side: BorderSide(color: RafiqColors.gold, width: 1.5),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            customBorder: const CircleBorder(),
            child: SizedBox(
              width: 264,
              height: 264,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 240,
                    height: 240,
                    child: CircularProgressIndicator(
                      value: session.progress,
                      strokeWidth: 10,
                      backgroundColor: RafiqColors.gold.withValues(alpha: 0.18),
                      valueColor: AlwaysStoppedAnimation<Color>(
                        session.goalReached
                            ? RafiqColors.gold
                            : RafiqColors.emeraldSoft,
                      ),
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${session.count}',
                        style: theme.textTheme.displayLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: session.goalReached ? RafiqColors.gold : null,
                        ),
                      ),
                      Text(
                        'من ${session.goal}',
                        style: theme.textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 6),
                      Icon(
                        Icons.touch_app_outlined,
                        color:
                            theme.colorScheme.onSurface.withValues(alpha: 0.5),
                      ),
                      Text(
                        'اضغط للعدّ',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------- رقائق الجلسات
class _SessionChips extends StatelessWidget {
  const _SessionChips({
    required this.state,
    required this.onSelect,
    required this.onAddCustom,
  });

  final TasbeehState state;
  final ValueChanged<String> onSelect;
  final VoidCallback onAddCustom;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final session in state.sessions) ...[
            ChoiceChip(
              label: Text(session.dhikrText),
              selected: session.id == state.active?.id,
              onSelected: (_) => onSelect(session.id),
            ),
            const SizedBox(width: 8),
          ],
          ActionChip(
            avatar: const Icon(Icons.add, size: 18),
            label: const Text('ذكر مخصص'),
            onPressed: onAddCustom,
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------- اختيار الهدف
class _GoalSelector extends StatelessWidget {
  const _GoalSelector({
    required this.session,
    required this.onGoal,
    required this.onCustomGoal,
  });

  final TasbeehSession session;
  final ValueChanged<int> onGoal;
  final VoidCallback onCustomGoal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Text('الهدف', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            for (final goal in presetGoals)
              ChoiceChip(
                label: Text('$goal'),
                selected: session.goal == goal,
                onSelected: (_) => onGoal(goal),
              ),
            ChoiceChip(
              label: Text(
                presetGoals.contains(session.goal)
                    ? 'مخصص'
                    : 'مخصص: ${session.goal}',
              ),
              selected: !presetGoals.contains(session.goal),
              onSelected: (_) => onCustomGoal(),
            ),
          ],
        ),
      ],
    );
  }
}

// --------------------------------------------------------------- الإحصاءات
class _StatsCard extends StatelessWidget {
  const _StatsCard({required this.state, required this.now});

  final TasbeehState state;
  final DateTime now;

  static const _weekdayNames = [
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final days = last7Days(state.dailyLog, now);
    final maxTotal = days.map((d) => d.total).fold(0, (a, b) => a > b ? a : b);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('سجلّك', style: theme.textTheme.titleMedium),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _StatValue(
                  label: 'اليوم',
                  value: todayTotal(state.dailyLog, now),
                ),
                _StatValue(
                  label: 'آخر 7 أيام',
                  value: last7DaysTotal(state.dailyLog, now),
                ),
                _StatValue(
                  label: 'إجمالي الذكر الحالي',
                  value: state.active?.totalCount ?? 0,
                ),
              ],
            ),
            const SizedBox(height: 14),
            for (final day in days)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    SizedBox(
                      width: 86,
                      child: Text(
                        day.date.day == now.day && day.date.month == now.month
                            ? 'اليوم'
                            : _weekdayNames[day.date.weekday - 1],
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    Expanded(
                      child: LinearProgressIndicator(
                        value: maxTotal == 0 ? 0 : day.total / maxTotal,
                        minHeight: 8,
                        borderRadius: BorderRadius.circular(4),
                        backgroundColor:
                            RafiqColors.gold.withValues(alpha: 0.15),
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          RafiqColors.emeraldSoft,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 48,
                      child: Text(
                        '${day.total}',
                        textAlign: TextAlign.end,
                        style: theme.textTheme.bodySmall
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StatValue extends StatelessWidget {
  const _StatValue({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Text(
          '$value',
          style: theme.textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        Text(label, style: theme.textTheme.bodySmall),
      ],
    );
  }
}

// ------------------------------------------------------------ كل الجلسات
class _SessionsCard extends StatelessWidget {
  const _SessionsCard({required this.state, required this.notifier});

  final TasbeehState state;
  final TasbeehNotifier notifier;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text('جلساتي', style: theme.textTheme.titleMedium),
            ),
            for (final session in state.sessions)
              ListTile(
                leading: Icon(
                  session.id == state.active?.id
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  color: RafiqColors.gold,
                ),
                title: Text(session.dhikrText),
                subtitle: Text(
                  'العدّاد ${session.count}/${session.goal} • '
                  'الإجمالي ${session.totalCount} • '
                  'جولات مكتملة ${session.completedRounds}',
                ),
                trailing: state.sessions.length > 1
                    ? IconButton(
                        icon: const Icon(Icons.delete_outline),
                        tooltip: 'حذف الجلسة',
                        onPressed: () => notifier.deleteSession(session.id),
                      )
                    : null,
                onTap: () => notifier.selectSession(session.id),
              ),
          ],
        ),
      ),
    );
  }
}

// --------------------------------------------------------------- الإعدادات
class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.state, required this.notifier});

  final TasbeehState state;
  final TasbeehNotifier notifier;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Column(
        children: [
          SwitchListTile(
            secondary: const Icon(Icons.vibration, color: RafiqColors.gold),
            title: const Text('الاهتزاز عند العدّ'),
            subtitle: const Text('اهتزاز أقوى عند إكمال الهدف'),
            value: state.hapticsEnabled,
            onChanged: notifier.setHaptics,
          ),
          SwitchListTile(
            secondary:
                const Icon(Icons.volume_up_outlined, color: RafiqColors.gold),
            title: const Text('صوت عند العدّ'),
            subtitle: const Text('صوت حبة مسبحة هادئ، ويصمت في وضع الصامت'),
            value: state.soundEnabled,
            onChanged: notifier.setSound,
          ),
        ],
      ),
    );
  }
}
