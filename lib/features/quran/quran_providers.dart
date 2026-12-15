import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/services/quran_service.dart';
import '../../shared/models/quran_models.dart';

final quranServiceProvider = Provider<QuranService>((ref) => QuranService());

/// قائمة السور الـ114 (fromCache عند العرض دون شبكة).
final surahsProvider =
    FutureProvider<({List<SurahInfo> surahs, bool fromCache})>(
  (ref) => ref.watch(quranServiceProvider).fetchSurahs(),
);

/// نص سورة واحدة.
final surahTextProvider = FutureProvider.family<SurahText, SurahInfo>(
  (ref, info) => ref.watch(quranServiceProvider).fetchSurah(info),
);

const _lastPositionKey = 'quran_last_position_v1';
const _favoritesKey = 'quran_favorites_v1';
const _fontSizeKey = 'quran_font_size_v1';

/// آخر موضع قراءة — يُحفظ تلقائياً ويُسترجع عند الفتح.
class LastPositionNotifier extends StateNotifier<ReadingPosition?> {
  LastPositionNotifier() : super(null) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_lastPositionKey);
    if (raw == null) return;
    try {
      state = ReadingPosition.fromJson(
          jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      // موضع تالف: نتجاهله.
    }
  }

  Future<void> save(ReadingPosition position) async {
    state = position;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastPositionKey, jsonEncode(position.toJson()));
  }
}

final lastPositionProvider =
    StateNotifierProvider<LastPositionNotifier, ReadingPosition?>(
  (ref) => LastPositionNotifier(),
);

/// المفضلة محفوظة محلياً.
class FavoritesNotifier extends StateNotifier<List<QuranFavorite>> {
  FavoritesNotifier() : super(const []) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_favoritesKey);
    if (raw == null) return;
    try {
      final data = jsonDecode(raw) as List<dynamic>;
      state = data
          .map((e) => QuranFavorite.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      // مفضلة تالفة: نتجاهلها.
    }
  }

  bool contains(QuranFavorite favorite) =>
      state.any((f) => f.key == favorite.key);

  Future<void> toggle(QuranFavorite favorite) async {
    state = contains(favorite)
        ? state.where((f) => f.key != favorite.key).toList()
        : [...state, favorite];
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _favoritesKey, jsonEncode(state.map((f) => f.toJson()).toList()));
  }
}

final favoritesProvider =
    StateNotifierProvider<FavoritesNotifier, List<QuranFavorite>>(
  (ref) => FavoritesNotifier(),
);

/// حجم خط القراءة محفوظ محلياً.
class QuranFontSizeNotifier extends StateNotifier<double> {
  QuranFontSizeNotifier() : super(26) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    state = (prefs.getDouble(_fontSizeKey) ?? 26).clamp(18, 42);
  }

  Future<void> set(double value) async {
    state = value.clamp(18, 42);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_fontSizeKey, state);
  }
}

final quranFontSizeProvider =
    StateNotifierProvider<QuranFontSizeNotifier, double>(
  (ref) => QuranFontSizeNotifier(),
);
