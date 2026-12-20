/// شاشة رمضان: المشهد الملكي/الزجاجي المعتمد (`RAFIQ-TRICKS.md`)
/// فوق أساس `ramadan_logic.dart` و`ramadan_providers.dart` وحدهما —
/// لا حساب هجري موازٍ هنا، ولا مواقيت من غير نظام الصلاة القائم.
///
/// قواعد ملزمة في كل سطر:
/// - **صدق التاريخ:** رمضان حسابي متوقع (1448هـ: الاثنين 8 فبراير
///   2027 بلا ضبط)، ليس إعلاناً رسمياً، والرؤية قد تحرّكه يوماً
///   وطول الشهر الحسابي 30 وقد يكون 29. ضبط الرؤية بيد المستخدم
///   بلغة «أُعلن مبكراً/متأخراً» لا برقم مجرد، وينعكس فوراً على
///   العدّاد والنجوم والإمساكية لأنها كلها من [RamadanStatus] واحد.
/// - **لا كذب بصري:** القمر تزييني تقريبي من يوم الشهر الهجري
///   ويُقال ذلك في الشاشة نفسها، لا رصد ولا دليل رؤية.
/// - **مواقيت حقيقية أو صمت صادق:** عدّاد الإفطار من مغرب موقع
///   المستخدم الفعلي (شبكة أو محفوظ موسوم)؛ التجريبي والغائب
///   رسالة بلا رقم واحد مخترع، والإمساكية أيام حقيقية وحدها كما
///   يسلّمها [imsakiaProvider] مع سبب أي نقص.
/// - **بلا ضغط:** لا سلاسل ولا دَين ولا نسبة جلد؛ ختمة تُعلَّم
///   وتُلغى بلمسة، وتقدّم يُرى خطّاً ذهبياً. صفر نص ديني هنا:
///   العشر الأواخر عناوين وأيام فقط، ولا دعاء إفطار متنازع عليه.
/// - **خفة A52:** صورة ثابتة واحدة (67KB، 720×1560، مفكوكة بمقاس
///   العرض) خلف `RepaintBoundary`، بطاقات شبه شفافة بلا
///   `BackdropFilter` حيّ ولا ظلال ولا أنيميشن مستمر. العدّاد
///   بالثواني معزول في [PrayerCountdownText] القائم، وبطاقة اليوم
///   تُعاد عند حدّ فعلي أو خطوة توهج فقط ([PrayerBoundaryBuilder]
///   القائم)، والمشهد والختمة لا يُعادان مع الثواني — مثبت
///   باختبار هوية الويدجت. صفوف الإمساكية `SliverList.builder`
///   تُبنى عند الاقتراب منها لا ثلاثين مرة عند الفتح. قياس إطارات
///   A52 الفعلي بوابة هاتف عرفات، لا يُدّعى من هنا.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/colors.dart';
import '../../app/theme/typography.dart';
import '../../core/utils/day_rollover.dart';
import '../../shared/models/prayer_time.dart';
import '../prayer/prayer_hero.dart';
import '../prayer/prayer_logic.dart';
import '../prayer/prayer_models.dart';
import '../prayer/prayer_providers.dart';
import 'ramadan_logic.dart';
import 'ramadan_providers.dart';
import 'ramadan_scene.dart';

/// صورة المشهد الملكي: مسجد رفيق الليلي بفوانيس وحبال نور،
/// 720×1560 في 67KB — نفس أصل المعاينة المعتمدة بمقاس التطبيق.
const String ramadanSceneAsset = 'assets/images/ramadan_scene.webp';

const _weekdays = [
  'الاثنين',
  'الثلاثاء',
  'الأربعاء',
  'الخميس',
  'الجمعة',
  'السبت',
  'الأحد',
];
const _months = [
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

/// «الاثنين، 8 فبراير 2027» — تاريخ ميلادي عربي كامل.
String ramadanGregorianLabel(DateTime date) =>
    '${_weekdays[date.weekday - 1]}، ${date.day} '
    '${_months[date.month - 1]} ${date.year}';

/// كلمة العدد بعد رقم الأيام المتبقية، بعربية سليمة.
String ramadanDaysWord(int days) => switch (days) {
      1 => 'يوم واحد',
      2 => 'يومان',
      >= 3 && <= 10 => 'أيام',
      _ => 'يوماً',
    };

/// ضبط الرؤية بلغة المستخدم لا برقم: الموجب أُعلن متأخراً عن
/// الحسابي (دلالة `ramadan_logic.dart` الواحدة).
String ramadanOffsetLabel(int offsetDays) => switch (offsetDays) {
      0 => 'كما هو حسابياً',
      1 => 'أُعلن متأخراً بيوم',
      2 => 'أُعلن متأخراً بيومين',
      -1 => 'أُعلن مبكراً بيوم',
      -2 => 'أُعلن مبكراً بيومين',
      _ => 'ضبط $offsetDays يوم',
    };

/// ألوان روحي الشاشة: ملكي داكن فوق المشهد، وزجاجي أبيض فاتح
/// ببطاقات شبه شفافة وخط شعرة — شفافية حقيقية بلا بلور حيّ،
/// وبلا ظل واحد في الروحين.
class _RamadanLook {
  const _RamadanLook(this.dark);

  final bool dark;

  Color get text => dark ? RafiqColors.creamText : RafiqColors.ink;
  Color get muted => dark
      ? RafiqColors.creamText.withValues(alpha: 0.74)
      : RafiqColors.inkSoft;
  Color get gold => dark ? RafiqColors.goldSoft : const Color(0xFF9A7B14);
  Color get card => dark
      ? const Color(0xFF0B2A20).withValues(alpha: 0.94)
      : Colors.white.withValues(alpha: 0.78);
  Color get cardBorder => dark
      ? RafiqColors.goldSoft.withValues(alpha: 0.55)
      : RafiqColors.gold.withValues(alpha: 0.42);
  Color get track => dark
      ? RafiqColors.creamText.withValues(alpha: 0.18)
      : RafiqColors.emerald.withValues(alpha: 0.14);
  Color get chip => dark
      ? RafiqColors.nightCardSoft.withValues(alpha: 0.85)
      : Colors.white.withValues(alpha: 0.65);

  /// نص فوق صورة المشهد نفسها: كريمي في الروحين، فالصورة ليلية.
  Color get onScene => RafiqColors.creamText;
}

class RamadanScreen extends ConsumerStatefulWidget {
  const RamadanScreen({super.key});

  static const String routeName = '/ramadan';

  @override
  ConsumerState<RamadanScreen> createState() => _RamadanScreenState();
}

class _RamadanScreenState extends ConsumerState<RamadanScreen>
    with WidgetsBindingObserver {
  /// مؤقّت الثانية الوحيد كما في الرئيسية (E12): العدّاد وحده
  /// يستمع له مباشرة، والشاشة لا تُعاد إلا عند تغيّر اليوم فعلاً.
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
    // رمضان المقصود قد تبدّل عند منتصف الليل (غرة أو عيد حسابي):
    // الإمساكية تُعاد من مزوّدها، لا تبقى على شهر أمس.
    ref.invalidate(imsakiaProvider);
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
    final dark = Theme.of(context).brightness == Brightness.dark;
    final look = _RamadanLook(dark);
    final offsetAsync = ref.watch(ramadanOffsetProvider);
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text('رمضان'),
        backgroundColor: Colors.transparent,
        foregroundColor: dark ? look.onScene : look.text,
        elevation: 0,
      ),
      body: offsetAsync.when(
        // بلا ضبط رؤية مقروء لا تاريخ يُعرض: صفر مؤقت قد يقفز يوماً
        // أمام عينه، وفشل القراءة خطأ صريح لا ضبط مخترع.
        loading: () => _RamadanBackdrop(
          look: look,
          child: const Center(child: CircularProgressIndicator()),
        ),
        error: (_, __) => _RamadanBackdrop(
          look: look,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'تعذر تحميل ضبط الرؤية المحفوظ، فلم تُعرض تواريخ '
                    'قد تكون على غير ضبطك، ولم يُكتب فوقه شيء.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: look.text, height: 1.6),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () => ref.invalidate(ramadanOffsetProvider),
                    child: const Text('حاول مرة أخرى'),
                  ),
                ],
              ),
            ),
          ),
        ),
        data: (offset) {
          final prayersAsync = ref.watch(prayerDaysProvider);
          final data = prayersAsync.valueOrNull;
          final tomorrow = DateTime(_today.year, _today.month, _today.day + 1);
          return RamadanScreenBody(
            status: ramadanStatus(_today, offsetDays: offset),
            offsetDays: offset,
            onOffsetChanged: (value) => unawaited(
              ref.read(ramadanOffsetProvider.notifier).setOffset(value),
            ),
            now: _now,
            today: data?.dayOf(_today),
            tomorrow: data?.dayOf(tomorrow),
            prayersLoading: prayersAsync.isLoading && data == null,
            khatma: ref.watch(khatmaProvider),
            onToggleJuz: (juz) =>
                unawaited(ref.read(khatmaProvider.notifier).toggleJuz(juz)),
            onCurrentJuz: (juz) => unawaited(
              ref.read(khatmaProvider.notifier).setCurrentJuz(juz),
            ),
            imsakia: ref.watch(imsakiaProvider),
            topPadding: MediaQuery.paddingOf(context).top + kToolbarHeight,
          );
        },
      ),
    );
  }
}

/// خلفية الروحين وحدها: المشهد ثابتاً ملء الشاشة داكناً (المسجد
/// والفوانيس خلف كل شيء، والبطاقات تمرّ فوق مائه)، وغسلة لؤلؤية
/// فاتحة — تدرّج مرسوم مرة لا صورة مبلورة ولا بلور حيّ.
class _RamadanBackdrop extends StatelessWidget {
  const _RamadanBackdrop({required this.look, required this.child});

  final _RamadanLook look;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!look.dark) {
      return DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFDCE5D8), RafiqColors.ivory, Color(0xFFF3E4C8)],
            stops: [0, 0.45, 1],
          ),
        ),
        child: child,
      );
    }
    final cacheWidth = (MediaQuery.sizeOf(context).width *
            MediaQuery.devicePixelRatioOf(context))
        .round()
        .clamp(360, 720);
    return Stack(
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: Image.asset(
              ramadanSceneAsset,
              // أصل 720 عرضاً: لا فكّ أكبر منه مهما علت كثافة الشاشة.
              cacheWidth: cacheWidth,
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              errorBuilder: (_, __, ___) =>
                  const ColoredBox(color: RafiqColors.nightBackground),
            ),
          ),
        ),
        // تعتيم هادئ نحو الأسفل حتى تُقرأ البطاقات والنصوص الصغيرة
        // فوق انعكاس الماء، بلا حجب المشهد في الأعلى.
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.transparent,
                  RafiqColors.nightBackground.withValues(alpha: 0.25),
                  RafiqColors.nightBackground.withValues(alpha: 0.72),
                ],
                stops: const [0, 0.55, 1],
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// جسم الشاشة كله من قيم صريحة — المزوّدات في [RamadanScreen]
/// وحدها، فتُختبر كل حالة (قبل/أثناء/بلا مواقيت/تجريبي) بلا شبكة
/// ولا تخزين، وبنبض ثوانٍ يملكه الاختبار.
class RamadanScreenBody extends StatelessWidget {
  const RamadanScreenBody({
    super.key,
    required this.status,
    required this.offsetDays,
    required this.onOffsetChanged,
    required this.now,
    required this.today,
    required this.tomorrow,
    required this.khatma,
    required this.onToggleJuz,
    required this.onCurrentJuz,
    required this.imsakia,
    this.prayersLoading = false,
    this.topPadding = 0,
  });

  final RamadanStatus status;
  final int offsetDays;
  final ValueChanged<int> onOffsetChanged;

  /// نبض الثانية: العدّاد وحده يستمع له مباشرة.
  final ValueNotifier<DateTime> now;

  /// مواقيت اليوم والغد بتاريخيهما الفعليين، أو null عند الغياب.
  /// التجريبي يصل موسوماً في [DayPrayers.isDemo] ويُرفض هنا رقماً.
  final DayPrayers? today;
  final DayPrayers? tomorrow;
  final bool prayersLoading;

  final AsyncValue<KhatmaState> khatma;
  final ValueChanged<int> onToggleJuz;
  final ValueChanged<int?> onCurrentJuz;
  final AsyncValue<RamadanImsakia> imsakia;
  final double topPadding;

  bool get _during => status.phase == RamadanPhase.during;

  /// مواقيت اليوم الحقيقية وحدها: التجريبي ليس مواقيت.
  DayPrayers? get _realToday => today != null && !today!.isDemo ? today : null;
  DayPrayers? get _realTomorrow =>
      tomorrow != null && !tomorrow!.isDemo ? tomorrow : null;

  @override
  Widget build(BuildContext context) {
    final look = _RamadanLook(Theme.of(context).brightness == Brightness.dark);
    return _RamadanBackdrop(
      look: look,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxWidth = constraints.maxWidth > 640 ? 640.0 : double.infinity;
          return Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(child: SizedBox(height: topPadding)),
                  _padded(_Hero(
                    look: look,
                    status: status,
                    cityLabel: _realToday?.cityLabel,
                  )),
                  const SliverToBoxAdapter(child: SizedBox(height: 14)),
                  if (_during)
                    _padded(_TodaySection(
                      look: look,
                      status: status,
                      now: now,
                      today: _realToday,
                      tomorrow: _realTomorrow,
                      demo: today?.isDemo ?? false,
                      loading: prayersLoading,
                    ))
                  else ...[
                    _padded(_BeforeCard(look: look, status: status)),
                    const SliverToBoxAdapter(child: SizedBox(height: 14)),
                    _padded(_offsetCard(look)),
                  ],
                  const SliverToBoxAdapter(child: SizedBox(height: 14)),
                  _padded(_KhatmaCard(
                    look: look,
                    khatma: khatma,
                    onToggleJuz: onToggleJuz,
                    onCurrentJuz: onCurrentJuz,
                  )),
                  const SliverToBoxAdapter(child: SizedBox(height: 14)),
                  _padded(_LastTenCard(look: look, status: status)),
                  const SliverToBoxAdapter(child: SizedBox(height: 14)),
                  ..._imsakiaSlivers(look),
                  if (_during) ...[
                    const SliverToBoxAdapter(child: SizedBox(height: 14)),
                    _padded(_offsetCard(look)),
                  ],
                  const SliverToBoxAdapter(child: SizedBox(height: 28)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _offsetCard(_RamadanLook look) => _OffsetCard(
        look: look,
        status: status,
        offsetDays: offsetDays,
        onOffsetChanged: onOffsetChanged,
      );

  static Widget _padded(Widget child) => SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: child,
        ),
      );

  List<Widget> _imsakiaSlivers(_RamadanLook look) {
    final header = _SectionTitle(
      look: look,
      title: 'الإمساكية',
      subtitle: 'فجر ومغرب موقعك بطريقتك، يوماً بيوم',
    );
    return imsakia.when(
      loading: () => [
        _padded(Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            _RamadanCard(
              look: look,
              child: Row(
                children: [
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text('تُحمَّل مواقيت رمضان لموقعك…',
                        style: TextStyle(color: look.muted)),
                  ),
                ],
              ),
            ),
          ],
        )),
      ],
      error: (_, __) => [
        _padded(Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            _RamadanCard(
              look: look,
              child: Text(
                'تعذر تحميل الإمساكية الآن، فلا جدول مخترعاً بدلها. '
                'حاول مرة أخرى لاحقاً.',
                style: TextStyle(color: look.muted, height: 1.6),
              ),
            ),
          ],
        )),
      ],
      data: (data) {
        final cached =
            data.days.any((day) => day.source == PrayerTimesSource.cache);
        return [
          _padded(Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header,
              if (data.failureLabel case final note?) ...[
                _RamadanCard(
                  look: look,
                  child: Text(note,
                      style: TextStyle(color: look.muted, height: 1.6)),
                ),
                const SizedBox(height: 8),
              ],
              if (data.days.isNotEmpty) ...[
                _ImsakiaColumns(look: look),
                const SizedBox(height: 6),
              ],
              if (cached && data.days.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    'فيها أيام من مواقيت محفوظة لنفس الموقع والإعدادات.',
                    style: TextStyle(color: look.muted, fontSize: 12),
                  ),
                ),
            ],
          )),
          // ثلاثون صفاً تُبنى عند الاقتراب منها، لا عند فتح الشاشة.
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverList.builder(
              itemCount: data.days.length,
              itemBuilder: (context, index) => _ImsakiaRow(
                look: look,
                day: data.days[index],
                ramadanDay: data.ramadanDayOf(data.days[index].date),
                isToday: sameDate(data.days[index].date, now.value),
              ),
            ),
          ),
        ];
      },
    );
  }
}

class _RamadanCard extends StatelessWidget {
  const _RamadanCard({
    required this.look,
    required this.child,
    this.padding = const EdgeInsets.all(18),
  });

  final _RamadanLook look;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: look.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: look.cardBorder),
      ),
      child: child,
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({
    required this.look,
    required this.title,
    this.subtitle,
  });

  final _RamadanLook look;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Transform.rotate(
            angle: 0.7853981633974483,
            child: Container(width: 7, height: 7, color: look.gold),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: look.dark ? look.onScene : look.text,
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (subtitle case final text?)
                  Text(text,
                      style: TextStyle(color: look.muted, fontSize: 12.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// البطل: العنوان، ثم المشهد بقوسه وقمره ونجومه. داكناً القوس فوق
/// خلفية الشاشة نفسها (لا صورة في بطاقة)، وفاتحاً المشهد الليلي
/// نفسه مؤطّراً فوق اللؤلؤي حتى تبقى التركيبات مقروءة — صورة
/// الغروب في معاينة الزجاجي أزحم من أن تحمل قمراً ونجوماً.
class _Hero extends StatelessWidget {
  const _Hero({required this.look, required this.status, this.cityLabel});

  final _RamadanLook look;
  final RamadanStatus status;
  final String? cityLabel;

  @override
  Widget build(BuildContext context) {
    final during = status.phase == RamadanPhase.during;
    final title = during
        ? '${status.ramadanDay} رمضان'
        : status.daysUntilStart <= 90
            ? 'رمضان يقترب'
            : 'رمضان القادم';
    final hijri = status.hijri;
    final subtitle = [
      if (during) '${hijri.year} هـ' else 'اليوم ${hijri.label} حسابياً',
      if (cityLabel case final city? when city.isNotEmpty) city,
    ].join('  ·  ');
    final titleColor = look.dark ? look.onScene : look.text;

    // القمر من يوم الشهر الهجري الحالي أياً كان: يكبر مع رمضان
    // أثناءه، وهو قمر الشهر الجاري قبله — تزييني في الحالين.
    final hijriLength = hijriMonthLength(hijri.year, hijri.month);
    final scene = SizedBox(
      height: look.dark ? 348 : 330,
      child: RamadanArchFrame(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 34, 18, 10),
          child: Column(
            children: [
              RamadanMoon(
                illumination: moonIllumination(hijri.day, hijriLength),
                waxing: (hijri.day - 1) * 2 <= hijriLength,
                size: 104,
              ),
              const SizedBox(height: 6),
              RamadanStars(
                monthLength: status.monthLength,
                currentDay: status.ramadanDay,
                allPast: status.phase == RamadanPhase.after,
              ),
              const Spacer(),
            ],
          ),
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Text(
            'رفيق',
            style: RafiqTypography.amiri(
              fontSize: 24,
              color: look.dark ? RafiqColors.goldSoft : look.gold,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Center(
          child: Text(
            title,
            style: RafiqTypography.amiri(
              fontSize: 44,
              height: 1.25,
              color: titleColor,
            ),
          ),
        ),
        Center(
          child: Text(
            subtitle,
            style: TextStyle(
              color:
                  look.dark ? look.onScene.withValues(alpha: 0.82) : look.muted,
              fontSize: 13.5,
            ),
          ),
        ),
        const SizedBox(height: 10),
        if (look.dark)
          scene
        else
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: look.cardBorder, width: 1.2),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(26.8),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: RepaintBoundary(
                      child: Image.asset(
                        ramadanSceneAsset,
                        cacheWidth: 720,
                        fit: BoxFit.cover,
                        // نافذة تُبقي السماء للقمر والمسجد تحتها.
                        alignment: const Alignment(0, -0.32),
                        errorBuilder: (_, __, ___) => const ColoredBox(
                          color: RafiqColors.nightBackground,
                        ),
                      ),
                    ),
                  ),
                  scene,
                ],
              ),
            ),
          ),
        const SizedBox(height: 6),
        Center(
          child: Text(
            'القمر والنجوم تزيين تقريبي من يوم الشهر، ليس رصداً '
            'ولا دليل رؤية',
            textAlign: TextAlign.center,
            style: TextStyle(
              color:
                  look.dark ? look.onScene.withValues(alpha: 0.72) : look.muted,
              fontSize: 11.5,
            ),
          ),
        ),
      ],
    );
  }
}

/// قبل رمضان: عدّاد الأيام الفلكي المعلن، بفانوس ينتظر.
class _BeforeCard extends StatelessWidget {
  const _BeforeCard({required this.look, required this.status});

  final _RamadanLook look;
  final RamadanStatus status;

  @override
  Widget build(BuildContext context) {
    final days = status.daysUntilStart;
    return _RamadanCard(
      look: look,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'المتبقّي على رمضان',
                  style: TextStyle(
                    color: look.gold,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                // 354 يوماً بخط كبير لا تُقصّ ولا تفيض: الرقم يصغر.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          '$days',
                          style: TextStyle(
                            color: look.text,
                            fontSize: 54,
                            height: 1.05,
                            fontWeight: FontWeight.w300,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        ramadanDaysWord(days),
                        style: TextStyle(color: look.text, fontSize: 18),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'الغرة المتوقعة حسابياً: '
                  '${ramadanGregorianLabel(status.startDate)}',
                  style: TextStyle(color: look.text, height: 1.5),
                ),
                const SizedBox(height: 2),
                Text(
                  'ليست إعلاناً رسمياً — يثبت الشهر بالرؤية، وقد '
                  'يختلف يوماً، وطوله الحسابي ${status.monthLength} '
                  'يوماً وقد يكون 29.',
                  style:
                      TextStyle(color: look.muted, fontSize: 12.5, height: 1.6),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          RamadanLantern(glow: 0.25, size: 96, lineColor: look.gold),
        ],
      ),
    );
  }
}

/// ضبط الرؤية: يوم أبكر/أتأخر بيد المستخدم، ونتيجته أمامه فوراً.
class _OffsetCard extends StatelessWidget {
  const _OffsetCard({
    required this.look,
    required this.status,
    required this.offsetDays,
    required this.onOffsetChanged,
  });

  final _RamadanLook look;
  final RamadanStatus status;
  final int offsetDays;
  final ValueChanged<int> onOffsetChanged;

  @override
  Widget build(BuildContext context) {
    final during = status.phase == RamadanPhase.during;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionTitle(look: look, title: 'ضبط الرؤية'),
        _RamadanCard(
          look: look,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'التواريخ هنا حسابية. إن أُعلن الشهر عندك بيوم مختلف، '
                'اضبطه هنا ويتحرك العدّاد والنجوم والإمساكية معه.',
                style: TextStyle(color: look.muted, height: 1.6),
              ),
              const SizedBox(height: 12),
              Center(
                child: Text(
                  ramadanOffsetLabel(offsetDays),
                  style: TextStyle(
                    color: look.text,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Center(
                child: Text(
                  during
                      ? 'بدأ رمضان بهذا الضبط: '
                          '${ramadanGregorianLabel(status.startDate)}'
                      : 'الغرة بهذا الضبط: '
                          '${ramadanGregorianLabel(status.startDate)}',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: look.muted, fontSize: 12.5),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: offsetDays > ramadanOffsetMin
                          ? () => onOffsetChanged(offsetDays - 1)
                          : null,
                      child: const Text('يوم أبكر'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: offsetDays < ramadanOffsetMax
                          ? () => onOffsetChanged(offsetDays + 1)
                          : null,
                      child: const Text('يوم أتأخر'),
                    ),
                  ),
                ],
              ),
              if (offsetDays != 0)
                Center(
                  child: TextButton(
                    onPressed: () => onOffsetChanged(0),
                    child: const Text('رجوع للحسابي'),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

enum _DayState { beforeFajr, fasting, afterMaghrib, noTimes }

/// لحظة يوم الصيام: ما يتغير عند الحدود وخطوات التوهج فقط.
class _DayMoment {
  const _DayMoment(this.state, this.progress);

  final _DayState state;
  final double progress;

  /// بصمة الحدّ: الحالة وخطوة توهج من 24 — الفانوس ينوّر كل
  /// نحو نصف ساعة صيام، لا مع كل ثانية، والعدّاد وحده حيّ.
  String get signature => '${state.name}|${(progress * 24).floor()}';
}

/// بطاقة اليوم أثناء رمضان، معزولة الحدود عن نبض الثواني.
class _TodaySection extends StatelessWidget {
  const _TodaySection({
    required this.look,
    required this.status,
    required this.now,
    required this.today,
    required this.tomorrow,
    required this.demo,
    required this.loading,
  });

  final _RamadanLook look;
  final RamadanStatus status;
  final ValueNotifier<DateTime> now;
  final DayPrayers? today;
  final DayPrayers? tomorrow;
  final bool demo;
  final bool loading;

  DateTime? _time(DayPrayers? day, PrayerKey key) => day?.prayerOf(key)?.time;

  _DayMoment _moment(DateTime current) {
    final fajr = _time(today, PrayerKey.fajr);
    final maghrib = _time(today, PrayerKey.maghrib);
    if (fajr == null || maghrib == null || !maghrib.isAfter(fajr)) {
      return const _DayMoment(_DayState.noTimes, 0);
    }
    if (current.isBefore(fajr)) {
      return const _DayMoment(_DayState.beforeFajr, 0);
    }
    if (!current.isBefore(maghrib)) {
      return const _DayMoment(_DayState.afterMaghrib, 1);
    }
    return _DayMoment(
      _DayState.fasting,
      fastingProgress(fajr: fajr, maghrib: maghrib, now: current),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PrayerBoundaryBuilder(
      now: now,
      signatureOf: (current) => _moment(current).signature,
      builder: (context, snapshot) => _card(_moment(snapshot)),
    );
  }

  Widget _card(_DayMoment moment) {
    final fajr = _time(today, PrayerKey.fajr);
    final maghrib = _time(today, PrayerKey.maghrib);
    final isha = _time(today, PrayerKey.isha);
    final tomorrowFajr = _time(tomorrow, PrayerKey.fajr);

    if (moment.state == _DayState.noTimes) {
      return _RamadanCard(
        look: look,
        child: Row(
          children: [
            Expanded(
              child: Text(
                loading
                    ? 'تُحمَّل مواقيت موقعك الحقيقية…'
                    : demo
                        ? 'المواقيت المتاحة الآن تجريبية وليست فعلية، '
                            'فلا عدّاد إفطار منها. افتح التطبيق مرة بنت '
                            'وستُحفظ مواقيت موقعك.'
                        : 'مواقيت اليوم الحقيقية غير متاحة الآن، فلا '
                            'عدّاد إفطار مخترع. تحقق من الموقع والاتصال '
                            'في شاشة الصلاة.',
                style: TextStyle(color: look.muted, height: 1.65),
              ),
            ),
            const SizedBox(width: 8),
            RamadanLantern(glow: 0.18, size: 78, lineColor: look.gold),
          ],
        ),
      );
    }

    final (title, target, targetLabel) = switch (moment.state) {
      _DayState.beforeFajr => ('سحور هادئ', fajr, 'المتبقّي على أذان الفجر'),
      _DayState.fasting => ('المتبقّي على الإفطار', maghrib, null),
      _DayState.afterMaghrib => (
          'تقبّل الله صيامك',
          tomorrowFajr,
          tomorrowFajr == null ? null : 'المتبقّي على فجر غداً',
        ),
      _DayState.noTimes => ('', null, null),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _RamadanCard(
          look: look,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: look.gold,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (targetLabel case final label?) ...[
                      const SizedBox(height: 2),
                      Text(label,
                          style: TextStyle(color: look.muted, fontSize: 12.5)),
                    ],
                    if (target case final at?) ...[
                      const SizedBox(height: 2),
                      // النص الوحيد الذي يُعاد بناؤه كل ثانية، وبخط
                      // كبير يصغر بدل أن يُقصّ (درس عدّاد الويدجت).
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: PrayerCountdownText(
                          now: now,
                          target: at,
                          style: TextStyle(
                            color: look.text,
                            fontSize: 46,
                            height: 1.12,
                            fontWeight: FontWeight.w300,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                    if (moment.state == _DayState.fasting) ...[
                      const SizedBox(height: 10),
                      RamadanHairlineProgress(
                        value: moment.progress,
                        trackColor: look.track,
                      ),
                    ],
                    if (today!.source == PrayerTimesSource.cache) ...[
                      const SizedBox(height: 8),
                      Text(
                        'مواقيت محفوظة لنفس الموقع والإعدادات',
                        style: TextStyle(color: look.muted, fontSize: 11.5),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              RamadanLantern(
                glow: ramadanLanternGlow(moment.progress),
                size: 104,
                lineColor: look.gold,
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        // عنوان يلتفّ سطرين لا يجعل بطاقته أطول من أختيها.
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (maghrib != null)
                _TimeChip(
                  look: look,
                  label: 'الإفطار · المغرب',
                  time: maghrib,
                ),
              if (isha != null) ...[
                const SizedBox(width: 10),
                _TimeChip(look: look, label: 'العشاء', time: isha),
              ],
              if (tomorrowFajr != null) ...[
                const SizedBox(width: 10),
                _TimeChip(look: look, label: 'فجر غداً', time: tomorrowFajr),
              ] else if (fajr != null) ...[
                const SizedBox(width: 10),
                _TimeChip(look: look, label: 'فجر اليوم', time: fajr),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _TimeChip extends StatelessWidget {
  const _TimeChip({
    required this.look,
    required this.label,
    required this.time,
  });

  final _RamadanLook look;
  final String label;
  final DateTime time;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: _RamadanCard(
        look: look,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        child: Column(
          children: [
            Transform.rotate(
              angle: 0.7853981633974483,
              child: Container(width: 6, height: 6, color: look.gold),
            ),
            const SizedBox(height: 7),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(color: look.muted, fontSize: 12.5),
            ),
            const SizedBox(height: 2),
            Text(
              formatClock(time),
              style: TextStyle(
                color: look.text,
                fontSize: 19,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// الختمة: ثلاثون جزءاً، لمسة تعلّم وتُلغي، ولمسة طويلة موضع
/// حالي. بلا سلاسل ولا دَين ولا «متأخر» — أكمل من حيث وقفت.
class _KhatmaCard extends StatelessWidget {
  const _KhatmaCard({
    required this.look,
    required this.khatma,
    required this.onToggleJuz,
    required this.onCurrentJuz,
  });

  final _RamadanLook look;
  final AsyncValue<KhatmaState> khatma;
  final ValueChanged<int> onToggleJuz;
  final ValueChanged<int?> onCurrentJuz;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionTitle(look: look, title: 'ختمة رمضان'),
        _RamadanCard(
          look: look,
          child: khatma.when(
            loading: () => Text('تُحمَّل ختمتك المحفوظة…',
                style: TextStyle(color: look.muted)),
            // فشل تحميل لا يُعرض ختمة فارغة أبداً، ولا لمسة تكتب فوقه.
            error: (_, __) => Text(
              'تعذر تحميل ختمتك المحفوظة، فلم تُعرض فارغة ولم يُكتب '
              'فوقها شيء. تقدمك كما هو على هاتفك.',
              style: TextStyle(color: look.muted, height: 1.65),
            ),
            data: (state) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        state.isComplete
                            ? 'ختمة كاملة — تقبّل الله'
                            : state.currentJuz != null
                                ? 'أكمل من حيث وقفت: الجزء '
                                    '${state.currentJuz}'
                                : 'أكمل من حيث وقفت، على مهلك',
                        style: TextStyle(color: look.text, height: 1.5),
                      ),
                    ),
                    Text(
                      '${state.completedCount} من 30',
                      style: TextStyle(
                        color: look.gold,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                RamadanHairlineProgress(
                  value: state.completedCount / 30,
                  trackColor: look.track,
                ),
                const SizedBox(height: 14),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 6,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                  ),
                  itemCount: 30,
                  itemBuilder: (context, index) {
                    final juz = index + 1;
                    return _JuzCell(
                      look: look,
                      juz: juz,
                      completed: state.completedJuz.contains(juz),
                      current: state.currentJuz == juz,
                      onTap: () => onToggleJuz(juz),
                      onLongPress: () => onCurrentJuz(
                        state.currentJuz == juz ? null : juz,
                      ),
                    );
                  },
                ),
                const SizedBox(height: 10),
                Text(
                  'لمسة تعلّم الجزء أو تُلغيه، ولمسة طويلة تجعله '
                  'موضعك الحالي. لا سلاسل ولا حساب تأخير.',
                  style:
                      TextStyle(color: look.muted, fontSize: 12, height: 1.6),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _JuzCell extends StatelessWidget {
  const _JuzCell({
    required this.look,
    required this.juz,
    required this.completed,
    required this.current,
    required this.onTap,
    required this.onLongPress,
  });

  final _RamadanLook look;
  final int juz;
  final bool completed;
  final bool current;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'الجزء $juz${completed ? '، منجز' : ''}'
          '${current ? '، موضعك الحالي' : ''}',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            decoration: BoxDecoration(
              color: completed ? RafiqColors.gold : look.chip,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: current
                    ? (look.dark ? RafiqColors.goldPale : RafiqColors.emerald)
                    : look.cardBorder,
                width: current ? 2 : 1,
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Text(
                  '$juz',
                  style: TextStyle(
                    color: completed ? RafiqColors.ink : look.text,
                    fontSize: 16,
                    fontWeight: completed ? FontWeight.w800 : FontWeight.w500,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (current)
                  Positioned(
                    bottom: 4,
                    child: Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: completed ? RafiqColors.ink : look.gold,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// العشر الأواخر والوترية: عناوين وأيام فقط، صفر نص ديني.
/// الليلة تبدأ من مغرب اليوم الذي قبلها، وتُصاغ كذلك لا أن
/// يُدّعى أن نهار اليوم ليلة.
class _LastTenCard extends StatelessWidget {
  const _LastTenCard({required this.look, required this.status});

  final _RamadanLook look;
  final RamadanStatus status;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionTitle(
          look: look,
          title: 'العشر الأواخر',
          subtitle: status.isLastTen
              ? 'أنت فيها — من 21 رمضان إلى آخر الشهر'
              : 'من 21 رمضان إلى آخر الشهر',
        ),
        _RamadanCard(
          look: look,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'الليالي الوترية — الليلة تبدأ من مغرب اليوم الذي قبلها:',
                style: TextStyle(color: look.muted, height: 1.6),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final night in oddNights(status.monthLength))
                    _NightChip(
                      look: look,
                      night: night,
                      // مغرب اليوم يفتح ليلة الغد: هذا وحده ما يُميَّز.
                      startsTonight: status.ramadanDay == night - 1,
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _NightChip extends StatelessWidget {
  const _NightChip({
    required this.look,
    required this.night,
    required this.startsTonight,
  });

  final _RamadanLook look;
  final int night;
  final bool startsTonight;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: startsTonight
            ? RafiqColors.gold.withValues(alpha: look.dark ? 0.22 : 0.18)
            : look.chip,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: startsTonight ? look.gold : look.cardBorder,
          width: startsTonight ? 1.6 : 1,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'ليلة $night',
            style: TextStyle(
              color: look.text,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            startsTonight ? 'تبدأ مغرب اليوم' : 'من مغرب ${night - 1}',
            style: TextStyle(
              color: startsTonight ? look.gold : look.muted,
              fontSize: 11.5,
              fontWeight: startsTonight ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
        ],
      ),
    );
  }
}

class _ImsakiaColumns extends StatelessWidget {
  const _ImsakiaColumns({required this.look});

  final _RamadanLook look;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(color: look.muted, fontSize: 12);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: [
          Expanded(flex: 3, child: Text('اليوم', style: style)),
          Expanded(
              flex: 2,
              child: Text('الفجر', textAlign: TextAlign.center, style: style)),
          Expanded(
              flex: 2,
              child: Text('الإفطار · المغرب',
                  textAlign: TextAlign.center, style: style)),
          Expanded(
              flex: 2,
              child: Text('العشاء', textAlign: TextAlign.center, style: style)),
        ],
      ),
    );
  }
}

class _ImsakiaRow extends StatelessWidget {
  const _ImsakiaRow({
    required this.look,
    required this.day,
    required this.ramadanDay,
    required this.isToday,
  });

  final _RamadanLook look;
  final DayPrayers day;
  final int? ramadanDay;
  final bool isToday;

  String _clock(PrayerKey key) {
    final time = day.prayerOf(key)?.time;
    // غائب يُقال غائباً بشرطة، لا وقتاً مخمّناً.
    return time == null ? '—' : formatClock(time);
  }

  @override
  Widget build(BuildContext context) {
    final timeStyle = TextStyle(
      color: look.text,
      fontSize: 15.5,
      fontWeight: isToday ? FontWeight.w800 : FontWeight.w500,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isToday
              ? RafiqColors.gold.withValues(alpha: look.dark ? 0.16 : 0.14)
              : look.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isToday ? look.gold : look.cardBorder,
            width: isToday ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ramadanDay == null
                        ? ramadanGregorianLabel(day.date)
                        : '$ramadanDay رمضان${isToday ? ' · اليوم' : ''}',
                    style: TextStyle(
                      color: look.text,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${_weekdays[day.date.weekday - 1]} ${day.date.day} '
                    '${_months[day.date.month - 1]}',
                    style: TextStyle(color: look.muted, fontSize: 11.5),
                  ),
                ],
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(_clock(PrayerKey.fajr),
                  textAlign: TextAlign.center, style: timeStyle),
            ),
            Expanded(
              flex: 2,
              child: Text(_clock(PrayerKey.maghrib),
                  textAlign: TextAlign.center, style: timeStyle),
            ),
            Expanded(
              flex: 2,
              child: Text(_clock(PrayerKey.isha),
                  textAlign: TextAlign.center, style: timeStyle),
            ),
          ],
        ),
      ),
    );
  }
}
