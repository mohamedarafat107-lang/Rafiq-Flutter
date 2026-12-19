import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/colors.dart';
import '../../app/theme/typography.dart';
import 'azkar_models.dart';
import 'azkar_providers.dart';

/// مساعد فتح جلسة الأذكار الوحيد: تستعمله شاشة الأذكار وخط
/// أذكار اليوم في الرئيسية معاً — لا نسخ لمنطق جلسة ولا طريق
/// ثانٍ يتجاوز بوابات تحميل التقدم (E6/E14 داخل الشاشة نفسها).
void openAzkarSession(
  BuildContext context, {
  required String sessionId,
  required String title,
  required List<DhikrItem> items,
}) {
  if (items.isEmpty) return;
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) =>
          AzkarSessionScreen(sessionId: sessionId, title: title, items: items),
    ),
  );
}

/// شاشة قراءة قائمة أذكار: عدّاد تنازلي كبير بالضغط، انتقال تلقائي
/// للتالي بعد إكمال العدد، تقدم القسم، ومصدر الذكر ظاهر دائماً.
class AzkarSessionScreen extends ConsumerStatefulWidget {
  const AzkarSessionScreen({
    super.key,
    required this.sessionId,
    required this.title,
    required this.items,
  });

  /// معرّف الجلسة لحفظ التقدم والسجل (قسم أو favorites أو custom).
  final String sessionId;
  final String title;
  final List<DhikrItem> items;

  @override
  ConsumerState<AzkarSessionScreen> createState() => _AzkarSessionScreenState();
}

class _AzkarSessionScreenState extends ConsumerState<AzkarSessionScreen> {
  // E6: الجلسة لا توجد قبل وصول التقدم المحفوظ. القراءة القديمة
  // مرة واحدة في initState كانت تبدأ من الصفر لو فُتح القسم قبل
  // التحميل، ثم تكتب فوق تقدمه عند أول نقرة.
  AzkarSession? _sessionOrNull;
  bool _loadFailed = false;
  bool _recordedCompletion = false;

  /// لا تُلمس إلا بعد بناء الجلسة (البناء نفسه يحرس العرض).
  AzkarSession get _session => _sessionOrNull!;

  @override
  void initState() {
    super.initState();
    _startSession();
  }

  Future<void> _startSession() async {
    final loaded = await ref.read(azkarProgressProvider.notifier).loadReady;
    if (!mounted) return;
    setState(() {
      if (!loaded) {
        // فشل تحميل التقدم: لا جلسة من الصفر ولا كتابة فوق محفوظ
        // لم يُقرأ — رسالة صادقة وبياناته كما هي.
        _loadFailed = true;
        return;
      }
      final saved = ref.read(azkarProgressProvider)[widget.sessionId];
      _sessionOrNull = AzkarSession(widget.items, resume: saved);
    });
  }

  void _persistProgress() {
    ref
        .read(azkarProgressProvider.notifier)
        .save(widget.sessionId, _session.snapshot);
  }

  void _onTapCounter() {
    final result = _session.tap();
    setState(() {});
    switch (result) {
      case TapResult.counted:
        HapticFeedback.selectionClick();
        _persistProgress();
      case TapResult.advanced:
        HapticFeedback.mediumImpact();
        _persistProgress();
      case TapResult.finished:
        HapticFeedback.heavyImpact();
        _onFinished();
      case TapResult.endedIncomplete:
        HapticFeedback.mediumImpact();
        _persistProgress();
        _onEndedIncomplete();
    }
  }

  /// نهاية بمتخطيات (E14): رسالة صادقة لطيفة بلا ضغط، ولا سجل إكمال
  /// ولا مسح تقدم — تقدمه الفعلي محفوظ كما هو أياً كان اختياره.
  Future<void> _onEndedIncomplete() async {
    final done = _session.completedItems;
    final total = widget.items.length;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(
          Icons.favorite_outline,
          color: RafiqColors.gold,
          size: 48,
        ),
        title: const Text('تقبّل الله منك'),
        content: Text(
          'أكملت $done من $total في «${widget.title}»، وبقيت أذكار '
          'لم تكتمل، فلم يُسجَّل القسم مكتملاً. تقدمك محفوظ، وتقدر '
          'تكمل المتبقي الآن أو في أي وقت.',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              Navigator.of(context).pop();
            },
            child: const Text('إنهاء الآن'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              setState(() => _session.goToFirstIncomplete());
              _persistProgress();
            },
            child: const Text('إكمال المتبقي'),
          ),
        ],
      ),
    );
  }

  Future<void> _onFinished() async {
    if (!_recordedCompletion) {
      _recordedCompletion = true;
      await ref.read(azkarProgressProvider.notifier).clear(widget.sessionId);
      await ref.read(azkarHistoryProvider.notifier).add(
            CompletionRecord(
              categoryId: widget.sessionId,
              categoryTitle: widget.title,
              completedAt: DateTime.now(),
            ),
          );
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(
          Icons.check_circle,
          color: RafiqColors.gold,
          size: 48,
        ),
        title: const Text('تقبّل الله منك'),
        content: Text('أكملت «${widget.title}» وسُجّل في سجل الإكمال.'),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              setState(() {
                _session.restart();
                _recordedCompletion = false;
              });
              _persistProgress();
            },
            child: const Text('إعادة من الأول'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              Navigator.of(context).pop();
            },
            child: const Text('تم'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_sessionOrNull == null) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: SafeArea(
          child: Center(
            child: _loadFailed
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'تعذّر تحميل تقدمك المحفوظ في هذا القسم، فلم نبدأ '
                      'من الصفر ولم نلمس بياناتك. أغلق التطبيق وافتحه '
                      'مجدداً، وإن تكرر ذلك أخبرنا.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                  )
                : const CircularProgressIndicator(),
          ),
        ),
      );
    }
    final theme = Theme.of(context);
    final fontSize = ref.watch(azkarFontSizeProvider);
    final favorites = ref.watch(azkarFavoritesProvider);
    final item = _session.current;
    final isFavorite = favorites.contains(item.id);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          IconButton(
            tooltip: isFavorite ? 'إزالة من المفضلة' : 'إضافة للمفضلة',
            icon: Icon(
              isFavorite ? Icons.favorite : Icons.favorite_border,
              color: isFavorite ? RafiqColors.gold : null,
            ),
            onPressed: () =>
                ref.read(azkarFavoritesProvider.notifier).toggle(item.id),
          ),
          IconButton(
            tooltip: 'تصغير الخط',
            icon: const Icon(Icons.text_decrease),
            onPressed: () =>
                ref.read(azkarFontSizeProvider.notifier).adjustBy(-2),
          ),
          IconButton(
            tooltip: 'تكبير الخط',
            icon: const Icon(Icons.text_increase),
            onPressed: () =>
                ref.read(azkarFontSizeProvider.notifier).adjustBy(2),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'الذكر ${_session.index + 1} من ${widget.items.length}',
                        style: theme.textTheme.bodyMedium,
                      ),
                      Text(
                        '${(_session.progress * 100).round()}٪',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: RafiqColors.gold,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: _session.progress,
                      minHeight: 8,
                      backgroundColor:
                          theme.colorScheme.onSurface.withValues(alpha: 0.12),
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        RafiqColors.gold,
                      ),
                    ),
                  ),
                  if (_session.skippedBeforeCurrent > 0) ...[
                    const SizedBox(height: 6),
                    Text(
                      'أذكار لم تكتمل بعد: ${_session.skippedBeforeCurrent}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color:
                            theme.colorScheme.onSurface.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                child: Column(
                  children: [
                    Text(
                      item.text,
                      textAlign: TextAlign.center,
                      style: RafiqTypography.amiri(
                        fontSize: fontSize,
                        fontWeight: FontWeight.w500,
                        color: theme.colorScheme.onSurface,
                        height: 1.9,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Chip(
                      avatar: const Icon(
                        Icons.menu_book_outlined,
                        size: 18,
                        color: RafiqColors.gold,
                      ),
                      label: Text(item.source),
                    ),
                    if (item.virtue != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        item.virtue!,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurface
                              .withValues(alpha: 0.75),
                          height: 1.6,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            _CounterButton(
              remaining: _session.remaining,
              total: item.repeat,
              onTap: _onTapCounter,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  TextButton.icon(
                    onPressed: _session.index == 0
                        ? null
                        : () {
                            setState(() => _session.previous());
                            _persistProgress();
                          },
                    icon: const Icon(Icons.arrow_forward_ios, size: 16),
                    label: const Text('السابق'),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      setState(() => _session.resetCurrent());
                      _persistProgress();
                    },
                    icon: const Icon(Icons.restart_alt, size: 18),
                    label: const Text('إعادة العدّاد'),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      setState(() => _session.restart());
                      _persistProgress();
                    },
                    icon: const Icon(Icons.replay, size: 18),
                    label: const Text('من الأول'),
                  ),
                  TextButton.icon(
                    onPressed: _session.index >= widget.items.length - 1
                        ? null
                        : () {
                            setState(() => _session.next());
                            _persistProgress();
                          },
                    icon: const Icon(Icons.arrow_back_ios, size: 16),
                    label: const Text('التالي'),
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

/// زر العدّاد الدائري الكبير: يعرض المتبقّي وحلقة تقدم الذكر الحالي.
class _CounterButton extends StatelessWidget {
  const _CounterButton({
    required this.remaining,
    required this.total,
    required this.onTap,
  });

  final int remaining;
  final int total;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fraction = total == 0 ? 0.0 : remaining / total;
    return Semantics(
      button: true,
      label: 'عدّاد الذكر، تبقّى $remaining من $total، اضغط للعدّ',
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 168,
          height: 168,
          child: Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: 168,
                height: 168,
                child: CircularProgressIndicator(
                  value: fraction,
                  strokeWidth: 8,
                  backgroundColor: RafiqColors.emerald.withValues(alpha: 0.15),
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    RafiqColors.gold,
                  ),
                ),
              ),
              Container(
                width: 140,
                height: 140,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                    colors: [RafiqColors.emeraldSoft, RafiqColors.emeraldDeep],
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '$remaining',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 48,
                        fontWeight: FontWeight.w800,
                        height: 1,
                      ),
                    ),
                    Text(
                      'من $total — اضغط للعدّ',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
