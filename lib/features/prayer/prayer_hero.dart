/// بطل الصلاة المشترك بين الرئيسية وشاشة الصلاة (الواجهة الداخلية
/// الجديدة بروح الويدجت): صورة مسجد تتبدل بحدود مواقيت اليوم،
/// عدّاد حي بالثواني معزول، وبطاقة الستة.
///
/// قواعد ملزمة هنا:
/// - الفترة والتمييز من `widgetSky`/`widgetHighlightedKey` المختبرين
///   في `widget_design_logic.dart` — لا منطق موازٍ ولا ساعات ثابتة.
///   (اسمهما «widget» تاريخي؛ هما منطق مشترك ويدجت/تطبيق، ومرآة
///   Kotlin تبقى مطابقة لهما، فلا يُغيَّر معناهما هنا.)
/// - العدّاد وحده يُعاد بناؤه كل ثانية ([PrayerCountdownText])؛
///   الصورة والبطاقات لا تُعاد إلا عند تغيّر حدّ فعلي
///   ([PrayerBoundaryBuilder])، والصورة داخل `RepaintBoundary`.
/// - تمييز صادق: فجر الغد لا يلوّن فجر اليوم ويُوسم «غداً»،
///   ولا عدّاد مخترع عند غياب قادمة، والكاش/التجريبي موسومان.
library;

import 'package:flutter/material.dart';

import '../../app/theme/colors.dart';
import '../../app/theme/typography.dart';
import '../../shared/models/prayer_time.dart';
import '../friday/friday_theme.dart';
import 'prayer_logic.dart';
import 'prayer_models.dart';
import 'widget_design_logic.dart';

/// صورة البطل لفترة: أربع صور أصلية، والذهبي/الجمعة/الغروب بصورة
/// الغروب الدافئة — نفس إسناد مزود Kotlin في الويدجت حرفياً.
String heroPhotoAsset(WidgetSky sky) => switch (sky) {
      WidgetSky.night => 'assets/images/hero_mosque_night.webp',
      WidgetSky.dawn => 'assets/images/hero_mosque_dawn.webp',
      WidgetSky.day => 'assets/images/hero_mosque_day.webp',
      WidgetSky.golden ||
      WidgetSky.sunset ||
      WidgetSky.friday =>
        'assets/images/hero_mosque_sunset.webp',
    };

/// أيقونة صلاة مرسومة لرفيق (نفس أصول الويدجت): الفاتحة الذهبية
/// للقادمة على زمردي وللوضع الداكن، والداكنة الذهبية على العاجي.
String prayerIconAsset(
  PrayerKey key, {
  required bool highlighted,
  required bool dark,
}) =>
    'assets/images/prayer_ic_${key.name}'
    '${highlighted || dark ? '_next' : ''}.png';

/// لحظة عرض المواقيت: كل ما يتغير عند الحدود فقط، لا كل ثانية.
class PrayerMoment {
  const PrayerMoment({
    required this.sky,
    required this.next,
    required this.highlighted,
    required this.past,
  });

  /// فترة الصورة، أو null إن كان اليوم ناقص الأوقات (لا تخمين
  /// ولا انهيار: البطل يرجع لتدرج زمردي).
  final WidgetSky? sky;

  final ({PrayerTime prayer, bool isTomorrow})? next;

  /// عمود اليوم المميز: قادمة اليوم نفسه فقط.
  final PrayerKey? highlighted;

  /// أوقات اليوم التي مرّت (تُبهت).
  final Set<PrayerKey> past;

  /// بصمة الحدّ: تتغير عند عبور صلاة/فترة فقط، وثابتة بينهما
  /// مهما مرّت الثواني — بها يُعزل العدّاد عن بقية الواجهة.
  String get signature {
    final pastNames = past.map((k) => k.name).toList()..sort();
    return '${sky?.name}|${next?.prayer.time.millisecondsSinceEpoch}|'
        '${next?.isTomorrow}|${highlighted?.name}|${pastNames.join(',')}';
  }
}

PrayerMoment prayerMoment({
  required List<DayPrayers> days,
  required DayPrayers today,
  required DateTime now,
}) {
  final times = {for (final p in today.prayers) p.key: p.time};
  final complete = PrayerKey.values.every(times.containsKey);
  final next = nextObligatoryPrayer(days, now);
  return PrayerMoment(
    sky: complete ? widgetSky(now, times) : null,
    next: next,
    highlighted: widgetHighlightedKey(
      times,
      next?.prayer.time.millisecondsSinceEpoch,
    ),
    past: {
      for (final p in today.prayers)
        if (!p.time.isAfter(now)) p.key,
    },
  );
}

/// ملحوظة فشل تحديث الكاش (E4): كاش بلا `failure` يعني «معروض
/// والتحديث جارٍ» لا فشلاً، فلا ملحوظة تعذر كاذبة كل فتح متصل؛
/// شريحة «مواقيت محفوظة» في البطل تكفي قبل حسم التحديث.
String? cacheFailureNote(PrayerDaysData data) =>
    data.source == PrayerTimesSource.cache && data.failure != null
        ? 'مواقيت محفوظة لنفس الموقع والإعدادات، لأن التحديث تعذر '
            'بسبب ${prayerFailureReason(data.failure)}.'
        : null;

/// وسم يوم القادمة إن لم تكن اليوم: «غداً» للغد فعلاً، وتاريخ صريح
/// لأبعد منه — لا «غداً» ليوم ليس الغد.
String? nextDayBadge(
  ({PrayerTime prayer, bool isTomorrow})? next,
  DateTime today,
) {
  if (next == null || !next.isTomorrow) return null;
  final t = next.prayer.time;
  final diff = DateTime(t.year, t.month, t.day)
      .difference(DateTime(today.year, today.month, today.day))
      .inDays;
  return diff == 1 ? 'غداً' : '${t.day}/${t.month}';
}

/// يعيد بناء ابنه عند تغيّر بصمة حدّ فقط، لا مع كل نبضة ثانية.
///
/// المؤقّت الوحيد يبقى في الشاشة (E12: منتصف الليل وذكر اليوم)؛
/// هذا المكوّن يستمع لنبضه ويقارن البصمة، والعدّاد وحده يستمع
/// للنبض مباشرة في [PrayerCountdownText]. فالصورة والبطاقات لا
/// تُبنى ٦٠ مرة في الدقيقة، والحدّ (دخول صلاة، تبدل فترة، فجر
/// الغد) يظهر في نبضته الأولى.
class PrayerBoundaryBuilder extends StatefulWidget {
  const PrayerBoundaryBuilder({
    super.key,
    required this.now,
    required this.signatureOf,
    required this.builder,
  });

  final ValueNotifier<DateTime> now;
  final Object? Function(DateTime now) signatureOf;
  final Widget Function(BuildContext context, DateTime snapshot) builder;

  @override
  State<PrayerBoundaryBuilder> createState() => _PrayerBoundaryBuilderState();
}

class _PrayerBoundaryBuilderState extends State<PrayerBoundaryBuilder> {
  late DateTime _snapshot;
  late Object? _signature;

  @override
  void initState() {
    super.initState();
    _snapshot = widget.now.value;
    _signature = widget.signatureOf(_snapshot);
    widget.now.addListener(_onTick);
  }

  void _onTick() {
    final signature = widget.signatureOf(widget.now.value);
    if (signature == _signature) return;
    setState(() {
      _signature = signature;
      _snapshot = widget.now.value;
    });
  }

  @override
  void didUpdateWidget(PrayerBoundaryBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.now != widget.now) {
      oldWidget.now.removeListener(_onTick);
      widget.now.addListener(_onTick);
    }
    // بيانات جديدة من الأب: اللقطة والبصمة من الآن، لا من نبضة قديمة.
    _snapshot = widget.now.value;
    _signature = widget.signatureOf(_snapshot);
  }

  @override
  void dispose() {
    widget.now.removeListener(_onTick);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _snapshot);
}

/// العدّاد الحي بالثواني: النص الوحيد الذي يُعاد بناؤه كل ثانية.
class PrayerCountdownText extends StatelessWidget {
  const PrayerCountdownText({
    super.key,
    required this.now,
    required this.target,
    this.style,
  });

  final ValueNotifier<DateTime> now;
  final DateTime target;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<DateTime>(
      valueListenable: now,
      builder: (context, current, _) => Directionality(
        textDirection: TextDirection.ltr,
        child: Text(
          formatCountdown(target.difference(current)),
          maxLines: 1,
          style: style ??
              const TextStyle(
                fontSize: 42,
                height: 1.1,
                fontWeight: FontWeight.w700,
                color: Colors.white,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
        ),
      ),
    );
  }
}

/// أيقونة صلاة من أصول رفيق، بمقاس فكّ محدود.
class PrayerKeyIcon extends StatelessWidget {
  const PrayerKeyIcon({
    super.key,
    required this.prayerKey,
    required this.highlighted,
    this.size = 34,
  });

  final PrayerKey prayerKey;
  final bool highlighted;
  final double size;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Image.asset(
      prayerIconAsset(prayerKey, highlighted: highlighted, dark: dark),
      width: size,
      height: size,
      cacheWidth: 144,
      // أصل مفقود لا يُسقط الشاشة: فراغ بمقاس الأيقونة.
      errorBuilder: (_, __, ___) => SizedBox(width: size, height: size),
    );
  }
}

/// بطل صورة المسجد: القادمة وعدّادها الحي فوق مساحة الصورة الداكنة
/// (المسجد يساراً في الأصل، والنص في بداية RTL يميناً). بلا ارتفاع
/// ثابت يقصّ العدّاد: المحتوى يحدد الارتفاع والصورة تملأ خلفه.
class PrayerPhotoHero extends StatelessWidget {
  const PrayerPhotoHero({
    super.key,
    required this.data,
    required this.today,
    required this.moment,
    required this.now,
    this.subtitle,
    this.notes = const [],
  });

  final PrayerDaysData data;
  final DayPrayers today;
  final PrayerMoment moment;
  final ValueNotifier<DateTime> now;

  /// سطر تاريخ إضافي (شاشة الصلاة)؛ الرئيسية تاريخها في ترحيبها.
  final String? subtitle;

  /// ملاحظات صادقة (كاش/تجريبي) في بطاقة مقروءة تحت الصورة،
  /// لا نصاً طويلاً فوق فوتوغرافيا.
  final List<String> notes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sky = moment.sky;
    // الجمعة الدافئة نهاراً فقط: widgetSky يحسم النهار بحدود اليوم،
    // وFridayTheme يحسم الهوية — فجر الجمعة وليلها يبقيان فجراً وليلاً.
    final warmFriday =
        sky == WidgetSky.friday && FridayTheme.isFriday(today.date);
    final next = moment.next;
    final badge = nextDayBadge(next, today.date);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: RafiqColors.gold, width: 1.2),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(26.8),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final cacheWidth = (constraints.maxWidth *
                        MediaQuery.devicePixelRatioOf(context))
                    .round()
                    .clamp(320, 1600);
                return Stack(
                  children: [
                    Positioned.fill(
                      child: RepaintBoundary(
                        child: sky == null
                            ? const _EmeraldFallback()
                            : Image.asset(
                                heroPhotoAsset(sky),
                                // صورة الفترة وحدها في الشجرة، مفكوكة
                                // بمقاس العرض لا بأصلها الكامل دائماً.
                                cacheWidth: cacheWidth,
                                fit: BoxFit.cover,
                                // المسجد يسار الأصل: القصّ من اليسار
                                // يُبقيه والمساحة الداكنة خلف النص.
                                alignment: Alignment.centerLeft,
                                errorBuilder: (_, __, ___) =>
                                    const _EmeraldFallback(),
                              ),
                      ),
                    ),
                    // حجاب قراءة من جهة النص (يميناً فيزيائياً) حتى
                    // لا يعتمد التباين على صدفة الصورة.
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.centerRight,
                            end: Alignment.centerLeft,
                            colors: [
                              RafiqColors.emeraldDeep.withValues(alpha: 0.62),
                              RafiqColors.emeraldDeep.withValues(alpha: 0.18),
                              Colors.transparent,
                            ],
                            stops: const [0, 0.55, 0.85],
                          ),
                        ),
                      ),
                    ),
                    if (warmFriday)
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: FridayTheme.warmOverlay,
                          ),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              _HeroChip(
                                icon: Icons.location_on_outlined,
                                label: today.cityLabel,
                              ),
                              if (warmFriday)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: FridayTheme.badgeBackground,
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: RafiqColors.gold,
                                    ),
                                  ),
                                  child: Text(
                                    'يوم الجمعة',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: FridayTheme.badgeForeground,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              if (data.source == PrayerTimesSource.cache)
                                const _HeroChip(label: 'مواقيت محفوظة'),
                              if (data.source == PrayerTimesSource.demo)
                                const _HeroChip(label: 'بيانات تجريبية'),
                            ],
                          ),
                          if (subtitle != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              subtitle!,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: RafiqColors.creamText,
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          if (next == null)
                            Text(
                              'افتح رفيق متصلاً بالإنترنت لتحديث المواقيت القادمة',
                              style: RafiqTypography.amiri(
                                fontSize: 22,
                                height: 1.3,
                                color: RafiqColors.goldPale,
                              ),
                            )
                          else ...[
                            Text(
                              'الصلاة القادمة',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: RafiqColors.goldPale,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Wrap(
                              spacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  next.prayer.name,
                                  style: RafiqTypography.amiri(
                                    fontSize: 34,
                                    height: 1.25,
                                    color: Colors.white,
                                  ),
                                ),
                                if (badge != null)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: RafiqColors.gold,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      badge,
                                      style:
                                          theme.textTheme.bodySmall?.copyWith(
                                        color: RafiqColors.emeraldDeep,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerStart,
                              child: PrayerCountdownText(
                                now: now,
                                target: next.prayer.time,
                              ),
                            ),
                            Text(
                              'متبقي على الأذان • ${formatClock(next.prayer.time)}',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: RafiqColors.goldPale,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
        for (final note in notes) ...[
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Text(
                note,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _EmeraldFallback extends StatelessWidget {
  const _EmeraldFallback();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [RafiqColors.emeraldSoft, RafiqColors.emeraldDeep],
          ),
        ),
      );
}

class _HeroChip extends StatelessWidget {
  const _HeroChip({this.icon, required this.label});

  final IconData? icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: RafiqColors.emeraldDeep.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: RafiqColors.gold.withValues(alpha: 0.8)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: RafiqColors.goldPale),
            const SizedBox(width: 4),
          ],
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 190),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: RafiqColors.creamText,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

/// كم عموداً للستة؟ ستة في صف ما دام نصيب العمود يكفي «11:55 ص»
/// بخط النظام الحالي؛ شاشة ضيقة أو خط كبير ← ٣×٢ في البطاقة
/// نفسها، بدل قصّ الوقت أو تصغير خط اختاره المستخدم.
int sixPrayersColumns(double width, double textScale) =>
    width / 6 >= 50 * textScale ? 6 : 3;

/// الستة في بطاقة واحدة: أيقونة/اسم/وقت، القادمة (من اليوم نفسه)
/// دائرة زمردية في عمود ذهبي، والماضية باهتة. لون البطاقة من الثيم:
/// عاجية فاتحاً وزمردي عميق بخط عاجي داكناً — لا فرض فاتحة.
class SixPrayersCard extends StatelessWidget {
  const SixPrayersCard({
    super.key,
    required this.today,
    required this.moment,
  });

  final DayPrayers today;
  final PrayerMoment moment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final badge = nextDayBadge(moment.next, today.date);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 10, 6, 10),
        child: Column(
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
                final columns = sixPrayersColumns(
                  constraints.maxWidth,
                  scale,
                );
                return Column(
                  children: [
                    for (var start = 0;
                        start < today.prayers.length;
                        start += columns)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final prayer
                              in today.prayers.skip(start).take(columns))
                            Expanded(
                              child: _PrayerColumn(
                                prayer: prayer,
                                highlighted: prayer.key == moment.highlighted,
                                past: moment.past.contains(prayer.key),
                              ),
                            ),
                          // صف أخير ناقص (يوم ناقص البيانات) لا يمدد أعمدته.
                          for (var i = today.prayers
                                  .skip(start)
                                  .take(columns)
                                  .length;
                              i < columns;
                              i++)
                            const Expanded(child: SizedBox.shrink()),
                        ],
                      ),
                  ],
                );
              },
            ),
            if (badge != null && moment.next != null) ...[
              const SizedBox(height: 8),
              Text(
                'القادمة: ${moment.next!.prayer.name} $badge • '
                '${formatClock(moment.next!.prayer.time)}',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: theme.brightness == Brightness.dark
                      ? RafiqColors.goldPale
                      : RafiqColors.emeraldDeep,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PrayerColumn extends StatelessWidget {
  const _PrayerColumn({
    required this.prayer,
    required this.highlighted,
    required this.past,
  });

  final PrayerTime prayer;
  final bool highlighted;
  final bool past;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final nameColor = highlighted
        ? (dark ? RafiqColors.goldPale : RafiqColors.emeraldDeep)
        : theme.colorScheme.onSurface;
    return Container(
      key: ValueKey('prayer-column-${prayer.key.name}'),
      margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
      decoration: highlighted
          ? BoxDecoration(
              color: RafiqColors.gold.withValues(alpha: dark ? 0.16 : 0.18),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: RafiqColors.gold),
            )
          : null,
      child: Opacity(
        opacity: past && !highlighted ? 0.5 : 1,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 46,
              height: 46,
              alignment: Alignment.center,
              decoration: highlighted
                  ? BoxDecoration(
                      color: RafiqColors.emerald,
                      shape: BoxShape.circle,
                      border: Border.all(color: RafiqColors.gold),
                    )
                  : null,
              child: PrayerKeyIcon(
                prayerKey: prayer.key,
                highlighted: highlighted,
              ),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                prayer.name,
                maxLines: 1,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: 14,
                  height: 1.2,
                  fontWeight: highlighted ? FontWeight.w800 : FontWeight.w600,
                  color: nameColor,
                ),
              ),
            ),
            // «11:55 ص» في سدس العرض أخطر نقطة: الأعمدة تتكيف أولاً
            // (sixPrayersColumns)، والتصغير هنا حارس أخير لا قصّ.
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                formatClock(prayer.time),
                maxLines: 1,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 12.5,
                  height: 1.2,
                  fontWeight: highlighted ? FontWeight.w800 : FontWeight.w500,
                  color: nameColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
