import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/services/quran_service.dart';
import '../../core/utils/load_gate.dart';
import '../../core/utils/tolerant_json.dart';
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

// المفاتيح والصيغ كما هي منذ المرحلة الثالثة — E6/E11 لا يغيران
// مفتاحاً ولا صيغة محفوظة ولا يرحّلان شيئاً.
const _lastPositionKey = 'quran_last_position_v1';
const _favoritesKey = 'quran_favorites_v1';
const _fontSizeKey = 'quran_font_size_v1';

/// آخر موضع قراءة — يُحفظ تلقائياً ويُسترجع عند الفتح.
///
/// E6: الحفظ ينتظر تحميلاً ناجحاً، فلا يدهسه تحميل متأخر ولا
/// يُكتب فوق محفوظ لم يُقرأ بعد. فشل التحميل يغلق البوابة:
/// لا كتابة في هذه الجلسة والمحفوظ كما هو (انظر load_gate.dart).
class LastPositionNotifier extends StateNotifier<ReadingPosition?>
    with LoadGatedPrefs {
  LastPositionNotifier({PrefsLoader prefsLoader = defaultPrefsLoader})
      : super(null) {
    startGatedLoad(prefsLoader, _load);
  }

  Future<void> _load(SharedPreferences prefs) async {
    final raw = prefsString(prefs, _lastPositionKey);
    if (raw == null) return;
    // جذر غير مقروء يرمي = فشل تحميل يحفظ الأصل؛ وحقول تالفة
    // داخل جذر مقروء تُعالج في tryFromJson وحدها.
    state = ReadingPosition.tryFromJson(decodeJsonMap(raw));
  }

  Future<void> save(ReadingPosition position) async {
    if (!await loadReady) return;
    state = position;
    await gatedPrefs.setString(_lastPositionKey, jsonEncode(position.toJson()));
  }
}

final lastPositionProvider =
    StateNotifierProvider<LastPositionNotifier, ReadingPosition?>(
  (ref) => LastPositionNotifier(),
);

/// المفضلة محفوظة محلياً. بوابة E6 كما أعلاه، وعنصر تالف في
/// القائمة يُسقط وحده لا المفضلة كلها (E11).
class FavoritesNotifier extends StateNotifier<List<QuranFavorite>>
    with LoadGatedPrefs {
  FavoritesNotifier({PrefsLoader prefsLoader = defaultPrefsLoader})
      : super(const []) {
    startGatedLoad(prefsLoader, _load);
  }

  Future<void> _load(SharedPreferences prefs) async {
    final raw = prefsString(prefs, _favoritesKey);
    if (raw == null) return;
    state = decodeJsonList(raw)
        .map(QuranFavorite.tryFromJson)
        .whereType<QuranFavorite>()
        .toList();
  }

  bool contains(QuranFavorite favorite) =>
      state.any((f) => f.key == favorite.key);

  Future<void> toggle(QuranFavorite favorite) async {
    // الانتظار أولاً ثم الحساب من الحالة المحمَّلة: نقرة قبل
    // التحميل لا تدهس المفضلة المحفوظة ولا تُفقد هي.
    if (!await loadReady) return;
    state = contains(favorite)
        ? state.where((f) => f.key != favorite.key).toList()
        : [...state, favorite];
    await gatedPrefs.setString(
        _favoritesKey, jsonEncode(state.map((f) => f.toJson()).toList()));
  }
}

final favoritesProvider =
    StateNotifierProvider<FavoritesNotifier, List<QuranFavorite>>(
  (ref) => FavoritesNotifier(),
);

/// حجم خط القراءة محفوظ محلياً. بوابة E6 كما أعلاه؛ حقل مفرد
/// بنوع خاطئ يرجع لافتراضيه ولا يجمّد الخط.
class QuranFontSizeNotifier extends StateNotifier<double> with LoadGatedPrefs {
  QuranFontSizeNotifier({PrefsLoader prefsLoader = defaultPrefsLoader})
      : super(26) {
    startGatedLoad(prefsLoader, _load);
  }

  Future<void> _load(SharedPreferences prefs) async {
    state = (prefsDouble(prefs, _fontSizeKey) ?? 26).clamp(18, 42);
  }

  Future<void> set(double value) async {
    if (!await loadReady) return;
    state = value.clamp(18, 42);
    await gatedPrefs.setDouble(_fontSizeKey, state);
  }

  /// تكبير/تصغير نسبي من الحجم المحمَّل لا من لقطة واجهة قبل التحميل.
  Future<void> adjustBy(double delta) async {
    if (!await loadReady) return;
    state = (state + delta).clamp(18, 42);
    await gatedPrefs.setDouble(_fontSizeKey, state);
  }
}

final quranFontSizeProvider =
    StateNotifierProvider<QuranFontSizeNotifier, double>(
  (ref) => QuranFontSizeNotifier(),
);
