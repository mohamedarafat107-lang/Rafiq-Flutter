/// «أذكار اليوم» خطاً زمنياً في الرئيسية: خمسة أقسام حقيقية قائمة
/// من `azkar_data.dart` (الاستيقاظ، الصباح، بعد الصلاة، المساء،
/// النوم)، كل عقدة تفتح جلستها مباشرة بالمساعد المشترك الوحيد،
/// و«كل الأقسام» توصل لتبويب الأذكار كاملاً — لا محتوى مخترعاً،
/// ولا قسم مدفوناً، ولا آية يوم (مكانها خطة 2.1 بعد تدقيقها).
library;

import 'package:flutter/material.dart';

import '../../app/theme/colors.dart';
import '../../shared/models/prayer_time.dart';
import '../azkar/azkar_data.dart';
import '../azkar/azkar_models.dart';
import '../azkar/azkar_screen.dart';
import '../azkar/azkar_session_screen.dart';
import '../prayer/prayer_hero.dart' show PrayerBoundaryBuilder;
import '../prayer/prayer_models.dart';

/// أقسام الخط بترتيب اليوم، بمعرّفاتها الثابتة في البيانات.
const azkarTimelineIds = [
  'wake',
  'morning',
  'after_prayer',
  'evening',
  'sleep'
];

/// قطر دائرة العقدة — الخط والدوائر يقرآنه من هنا فلا ينفصلان.
const _nodeCircle = 50.0;

const _shortLabels = {
  'wake': 'الاستيقاظ',
  'morning': 'الصباح',
  'after_prayer': 'بعد الصلاة',
  'evening': 'المساء',
  'sleep': 'النوم',
};

/// قسم «الآن» المقترح بحدود مواقيت اليوم نفسه: قبل الفجر
/// الاستيقاظ، فالصباح حتى الظهر، فبعد الصلاة حتى العصر، فالمساء
/// حتى العشاء، فالنوم. اقتراح واجهة لطيف بلا ضغط، لا حكم شرعي
/// ولا إلغاء لوقت القسم المكتوب في وصفه الأصلي (يُعرض كما هو)،
/// وكل الأقسام مفتوحة في أي وقت. بلا مواقيت يوم: لا تمييز مخمّن.
String? currentAzkarId(DayPrayers? today, DateTime now) {
  if (today == null) return null;
  final fajr = today.prayerOf(PrayerKey.fajr)?.time;
  final dhuhr = today.prayerOf(PrayerKey.dhuhr)?.time;
  final asr = today.prayerOf(PrayerKey.asr)?.time;
  final isha = today.prayerOf(PrayerKey.isha)?.time;
  if (fajr == null || dhuhr == null || asr == null || isha == null) {
    return null;
  }
  if (now.isBefore(fajr)) return 'wake';
  if (now.isBefore(dhuhr)) return 'morning';
  if (now.isBefore(asr)) return 'after_prayer';
  if (now.isBefore(isha)) return 'evening';
  return 'sleep';
}

class AzkarDayTimeline extends StatelessWidget {
  const AzkarDayTimeline({
    super.key,
    required this.today,
    required this.now,
    required this.onAllSections,
  });

  /// مواقيت اليوم الفعلي إن توفرت؛ null عند التحميل/الخطأ/يوم
  /// غير مغطى — الأقسام نفسها دون إنترنت وتعمل دائماً.
  final DayPrayers? today;
  final ValueNotifier<DateTime> now;
  final VoidCallback onAllSections;

  @override
  Widget build(BuildContext context) {
    // التمييز يتجدد عند حدّ صلاة فقط، لا مع كل ثانية عدّاد.
    return PrayerBoundaryBuilder(
      now: now,
      signatureOf: (current) => currentAzkarId(today, current),
      builder: (context, snapshot) =>
          _build(context, currentAzkarId(today, snapshot)),
    );
  }

  Widget _build(BuildContext context, String? currentId) {
    final theme = Theme.of(context);
    final categories = [
      for (final id in azkarTimelineIds)
        if (azkarCategoryById(id) case final category?) category,
    ];
    final current = currentId == null ? null : azkarCategoryById(currentId);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'أذكار اليوم',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                // خط نظام ضخم لا يفيض بالعنوان: الزر ينكمش وحده.
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: theme.brightness == Brightness.dark
                            ? RafiqColors.goldSoft
                            : RafiqColors.emerald,
                      ),
                      onPressed: onAllSections,
                      icon: const Icon(Icons.chevron_left, size: 18),
                      label: const Text('كل الأقسام'),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            LayoutBuilder(
              builder: (context, constraints) {
                final nodeWidth = constraints.maxWidth / categories.length;
                // عيب هاتف 20 ديسمبر 2026: الخط المتواصل خلف العقد
                // كان يبان في الفاتح داخل الدوائر والأيقونات، لأن
                // دوائر الفاتح غير الحالية شفافة (ذهبي 0.14) بينما
                // الداكن معتم فحجبه. العلاج هندسي لا لوني: وصلات
                // قصيرة بين حواف الدوائر فقط، بفجوة 1dp عن كل حافة،
                // فلا خط تحت دائرة ولا أيقونة ولا نص في أي وضع.
                // ضيق لا يسع وصلة ← لا وصلة أصلاً، لا خط مقصوص.
                final segmentWidth = nodeWidth - _nodeCircle - 2;
                return Stack(
                  children: [
                    if (segmentWidth > 0)
                      for (var i = 0; i < categories.length - 1; i++)
                        Positioned(
                          top: _nodeCircle / 2 - 0.7,
                          left: nodeWidth * (i + 0.5) + _nodeCircle / 2 + 1,
                          width: segmentWidth,
                          child: Container(
                            key: ValueKey('azkar-timeline-segment-$i'),
                            height: 1.4,
                            color: RafiqColors.gold.withValues(alpha: 0.55),
                          ),
                        ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final category in categories)
                          Expanded(
                            child: _AzkarNode(
                              category: category,
                              current: category.id == currentId,
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
            if (current != null) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: RafiqColors.emerald,
                        foregroundColor: RafiqColors.creamText,
                      ),
                      onPressed: () => openAzkarSession(
                        context,
                        sessionId: current.id,
                        title: current.title,
                        items: current.items,
                      ),
                      child: Text('ابدأ ${current.title}'),
                    ),
                  ),
                  Text(
                    current.subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.7,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AzkarNode extends StatelessWidget {
  const _AzkarNode({required this.category, required this.current});

  final AzkarCategory category;
  final bool current;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return Semantics(
      button: true,
      label: category.title,
      child: InkWell(
        key: ValueKey('azkar-node-${category.id}'),
        borderRadius: BorderRadius.circular(18),
        onTap: () => openAzkarSession(
          context,
          sessionId: category.id,
          title: category.title,
          items: category.items,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              key: ValueKey('azkar-node-circle-${category.id}'),
              width: _nodeCircle,
              height: _nodeCircle,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: current
                    ? RafiqColors.emerald
                    : (dark
                        ? RafiqColors.nightCardSoft
                        : RafiqColors.gold.withValues(alpha: 0.14)),
                border: Border.all(
                  color: current
                      ? RafiqColors.gold
                      : RafiqColors.gold.withValues(alpha: 0.45),
                  width: current ? 1.6 : 1,
                ),
              ),
              child: Icon(
                AzkarScreen.iconFor(category.iconName),
                size: 24,
                color: current
                    ? RafiqColors.goldPale
                    : (dark ? RafiqColors.goldSoft : RafiqColors.gold),
              ),
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _shortLabels[category.id] ?? category.title,
                maxLines: 1,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 13,
                  fontWeight: current ? FontWeight.w800 : FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
