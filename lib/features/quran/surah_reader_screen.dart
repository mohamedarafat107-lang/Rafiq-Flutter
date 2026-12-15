import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/colors.dart';
import '../../app/theme/typography.dart';
import '../../core/services/quran_service.dart';
import '../../shared/models/quran_models.dart';
import 'quran_providers.dart';

/// شاشة قراءة سورة: آيات بالرسم العثماني كما في المصدر دون تعديل،
/// ترقيم آيات، حجم خط، حفظ آخر موضع، مفضلة، فاتح/داكن.
class SurahReaderScreen extends ConsumerStatefulWidget {
  const SurahReaderScreen({
    super.key,
    required this.info,
    this.initialAyah = 1,
  });

  final SurahInfo info;
  final int initialAyah;

  @override
  ConsumerState<SurahReaderScreen> createState() => _SurahReaderScreenState();
}

class _SurahReaderScreenState extends ConsumerState<SurahReaderScreen> {
  final _scrollController = ScrollController();
  final _ayahKeys = <int, GlobalKey>{};
  int? _highlightedAyah;
  bool _scrolledToInitial = false;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _savePosition(int ayahNumber) {
    setState(() => _highlightedAyah = ayahNumber);
    ref.read(lastPositionProvider.notifier).save(
          ReadingPosition(
            surahNumber: widget.info.number,
            surahName: widget.info.shortName,
            ayahNumber: ayahNumber,
          ),
        );
  }

  void _scrollToAyah(int ayahNumber, {int totalAyahs = 0, int attempt = 0}) {
    final key = _ayahKeys[ayahNumber];
    final context = key?.currentContext;
    if (context != null) {
      Scrollable.ensureVisible(
        context,
        alignment: 0.15,
        duration: const Duration(milliseconds: 350),
      );
      return;
    }
    // القائمة كسولة: آية بعيدة لم تُبنَ بعد. نقفز لموضع تقديري
    // بنسبتها من السورة ثم نعيد المحاولة حتى تُبنى وتظهر.
    if (attempt >= 6 || !_scrollController.hasClients) return;
    if (totalAyahs > 1) {
      final max = _scrollController.position.maxScrollExtent;
      final target = max * (ayahNumber - 1) / (totalAyahs - 1);
      _scrollController.jumpTo(target.clamp(0, max));
    }
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _scrollToAyah(ayahNumber,
          totalAyahs: totalAyahs, attempt: attempt + 1),
    );
  }

  @override
  Widget build(BuildContext context) {
    final surahAsync = ref.watch(surahTextProvider(widget.info));
    final fontSize = ref.watch(quranFontSizeProvider);
    final favorites = ref.watch(favoritesProvider);
    final surahFavorite = QuranFavorite(
      surahNumber: widget.info.number,
      surahName: widget.info.shortName,
    );
    final isFavorite = favorites.any((f) => f.key == surahFavorite.key);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.info.name,
          style: RafiqTypography.amiri(fontSize: 22),
        ),
        actions: [
          IconButton(
            tooltip: 'تصغير الخط',
            icon: const Icon(Icons.text_decrease),
            onPressed: () =>
                ref.read(quranFontSizeProvider.notifier).set(fontSize - 2),
          ),
          IconButton(
            tooltip: 'تكبير الخط',
            icon: const Icon(Icons.text_increase),
            onPressed: () =>
                ref.read(quranFontSizeProvider.notifier).set(fontSize + 2),
          ),
          IconButton(
            tooltip: isFavorite ? 'إزالة من المفضلة' : 'إضافة للمفضلة',
            icon: Icon(
              isFavorite ? Icons.bookmark : Icons.bookmark_border,
              color: isFavorite ? RafiqColors.gold : null,
            ),
            onPressed: () =>
                ref.read(favoritesProvider.notifier).toggle(surahFavorite),
          ),
        ],
      ),
      body: surahAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _ErrorView(
          message: error.toString(),
          onRetry: () => ref.invalidate(surahTextProvider(widget.info)),
        ),
        data: (surah) {
          if (!_scrolledToInitial && widget.initialAyah > 1) {
            _scrolledToInitial = true;
            _highlightedAyah = widget.initialAyah;
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => _scrollToAyah(widget.initialAyah,
                  totalAyahs: surah.ayahs.length),
            );
          }
          return Column(
            children: [
              _SurahHeader(info: widget.info, fromCache: surah.fromCache),
              Expanded(
                child: ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  itemCount: surah.ayahs.length,
                  itemBuilder: (context, index) {
                    final ayah = surah.ayahs[index];
                    final key =
                        _ayahKeys.putIfAbsent(ayah.numberInSurah, GlobalKey.new);
                    final highlighted =
                        _highlightedAyah == ayah.numberInSurah;
                    return InkWell(
                      key: key,
                      onTap: () => _savePosition(ayah.numberInSurah),
                      onLongPress: () => ref
                          .read(favoritesProvider.notifier)
                          .toggle(QuranFavorite(
                            surahNumber: widget.info.number,
                            surahName: widget.info.shortName,
                            ayahNumber: ayah.numberInSurah,
                          )),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 14),
                        decoration: BoxDecoration(
                          color: highlighted
                              ? RafiqColors.gold.withValues(alpha: 0.14)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(14),
                          border: highlighted
                              ? Border.all(
                                  color:
                                      RafiqColors.gold.withValues(alpha: 0.6))
                              : null,
                        ),
                        child: RichText(
                          textAlign: TextAlign.justify,
                          textDirection: TextDirection.rtl,
                          text: TextSpan(
                            style: RafiqTypography.amiri(
                              fontSize: fontSize,
                              fontWeight: FontWeight.w400,
                              height: 2.0,
                              color: theme.colorScheme.onSurface,
                            ),
                            children: [
                              TextSpan(text: ayah.text),
                              TextSpan(
                                text: ' ﴿${ayah.numberInSurah}﴾ ',
                                style: RafiqTypography.amiri(
                                  fontSize: fontSize * 0.8,
                                  color: RafiqColors.gold,
                                  height: 2.0,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: Text(
                  '${QuranService.sourceLabel} • اضغط آية لحفظ موضعك، '
                  'واضغط مطولاً لإضافتها للمفضلة',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SurahHeader extends StatelessWidget {
  const _SurahHeader({required this.info, required this.fromCache});

  final SurahInfo info;
  final bool fromCache;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [RafiqColors.emerald, RafiqColors.emeraldDeep],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: RafiqColors.gold.withValues(alpha: 0.55)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            '${info.revelationLabel} • ${info.numberOfAyahs} آية',
            style: const TextStyle(color: RafiqColors.goldPale),
          ),
          if (fromCache)
            const Text(
              'من التخزين المحلي — دون إنترنت',
              style: TextStyle(color: RafiqColors.goldPale, fontSize: 12),
            ),
        ],
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_outlined, size: 48),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: const Text('حاول مرة أخرى')),
          ],
        ),
      ),
    );
  }
}
