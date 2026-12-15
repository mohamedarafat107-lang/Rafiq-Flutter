import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/colors.dart';
import '../../app/theme/typography.dart';
import '../../core/services/quran_service.dart';
import '../../shared/models/quran_models.dart';
import 'quran_providers.dart';
import 'surah_reader_screen.dart';

/// شاشة القرآن الكريم: السور الـ114 من AlQuran Cloud، بحث بالاسم،
/// استكمال القراءة، وقسم مفضلة مستقل. تعمل دون إنترنت بعد أول تنزيل.
class QuranScreen extends ConsumerStatefulWidget {
  const QuranScreen({super.key});

  @override
  ConsumerState<QuranScreen> createState() => _QuranScreenState();
}

class _QuranScreenState extends ConsumerState<QuranScreen> {
  String _query = '';

  void _openSurah(SurahInfo info, {int ayah = 1}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SurahReaderScreen(info: info, initialAyah: ayah),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final surahsAsync = ref.watch(surahsProvider);
    final lastPosition = ref.watch(lastPositionProvider);
    final favorites = ref.watch(favoritesProvider);
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: surahsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.cloud_off_outlined, size: 48),
                  const SizedBox(height: 12),
                  Text(error.toString(), textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => ref.invalidate(surahsProvider),
                    child: const Text('حاول مرة أخرى'),
                  ),
                ],
              ),
            ),
          ),
          data: (result) {
            final all = result.surahs;
            final normalizedQuery = normalizeArabic(_query);
            final filtered = normalizedQuery.isEmpty
                ? all
                : all
                    .where((s) =>
                        normalizeArabic(s.name).contains(normalizedQuery) ||
                        normalizeArabic(s.shortName)
                            .contains(normalizedQuery) ||
                        s.englishName.toLowerCase().contains(normalizedQuery) ||
                        '${s.number}' == _query.trim())
                    .toList();

            SurahInfo? byNumber(int n) {
              for (final s in all) {
                if (s.number == n) return s;
              }
              return null;
            }

            return CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'القرآن الكريم',
                          style: RafiqTypography.amiri(
                            fontSize: 34,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        Text(
                          result.fromCache
                              ? '${QuranService.sourceLabel} • من التخزين المحلي — دون إنترنت'
                              : QuranService.sourceLabel,
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 14),
                        SearchBar(
                          hintText: 'ابحث عن سورة بالاسم أو الرقم',
                          leading: const Icon(Icons.search),
                          onChanged: (value) =>
                              setState(() => _query = value),
                        ),
                        if (lastPosition != null &&
                            byNumber(lastPosition.surahNumber) != null) ...[
                          const SizedBox(height: 14),
                          _ContinueReadingCard(
                            position: lastPosition,
                            onTap: () => _openSurah(
                              byNumber(lastPosition.surahNumber)!,
                              ayah: lastPosition.ayahNumber,
                            ),
                          ),
                        ],
                        if (favorites.isNotEmpty) ...[
                          const SizedBox(height: 18),
                          Text('المفضلة',
                              style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700)),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final favorite in favorites)
                                if (byNumber(favorite.surahNumber) != null)
                                  ActionChip(
                                    avatar: const Icon(Icons.bookmark,
                                        size: 16, color: RafiqColors.gold),
                                    label: Text(favorite.label),
                                    onPressed: () => _openSurah(
                                      byNumber(favorite.surahNumber)!,
                                      ayah: favorite.ayahNumber ?? 1,
                                    ),
                                  ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 18),
                        Text(
                          'السور (${filtered.length})',
                          style: theme.textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                ),
                if (filtered.isEmpty)
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.all(32),
                      child: Text(
                        'لا توجد سورة مطابقة لبحثك',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    sliver: SliverList.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final surah = filtered[index];
                        final isFav = favorites.any((f) =>
                            f.surahNumber == surah.number &&
                            f.ayahNumber == null);
                        return Card(
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: RafiqColors.emerald,
                              foregroundColor: RafiqColors.goldPale,
                              child: Text('${surah.number}'),
                            ),
                            title: Text(
                              surah.name,
                              style: RafiqTypography.amiri(fontSize: 22),
                            ),
                            subtitle: Text(
                              '${surah.revelationLabel} • '
                              '${surah.numberOfAyahs} آية',
                            ),
                            trailing: IconButton(
                              tooltip:
                                  isFav ? 'إزالة من المفضلة' : 'إضافة للمفضلة',
                              icon: Icon(
                                isFav
                                    ? Icons.bookmark
                                    : Icons.bookmark_border,
                                color: isFav ? RafiqColors.gold : null,
                              ),
                              onPressed: () => ref
                                  .read(favoritesProvider.notifier)
                                  .toggle(QuranFavorite(
                                    surahNumber: surah.number,
                                    surahName: surah.shortName,
                                  )),
                            ),
                            onTap: () => _openSurah(surah),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ContinueReadingCard extends StatelessWidget {
  const _ContinueReadingCard({required this.position, required this.onTap});

  final ReadingPosition position;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [RafiqColors.emerald, RafiqColors.emeraldDeep],
          ),
          borderRadius: BorderRadius.circular(18),
          border:
              Border.all(color: RafiqColors.gold.withValues(alpha: 0.55)),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const Icon(Icons.menu_book, color: RafiqColors.goldPale),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'استكمال القراءة',
                        style: TextStyle(
                          color: RafiqColors.goldPale,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'سورة ${position.surahName} — آية ${position.ayahNumber}',
                        style: const TextStyle(color: Colors.white),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.arrow_back_ios_new,
                    color: RafiqColors.goldPale, size: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
