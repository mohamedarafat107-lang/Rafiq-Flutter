import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'azkar_data.dart';
import 'azkar_models.dart';

/// حالة الأذكار المحفوظة محلياً (المرحلة الرابعة):
/// مفضلة، قائمة مخصصة، تقدم كل قسم، سجل إكمال، حجم خط، تذكيرات.
/// كلها في shared_preferences — دون إنترنت ودون مكتبات جديدة.

const _favoritesKey = 'azkar_favorites_v1';
const _customNameKey = 'azkar_custom_name_v1';
const _customIdsKey = 'azkar_custom_ids_v1';
const _progressKey = 'azkar_progress_v1';
const _historyKey = 'azkar_history_v1';
const _fontSizeKey = 'azkar_font_size_v1';
const _remindersKey = 'azkar_reminders_v1';

/// أقصى سجلات إكمال محفوظة (الأحدث أولاً).
const int maxHistoryRecords = 200;

// ------------------------------------------------------------------ المفضلة
class AzkarFavoritesNotifier extends StateNotifier<List<String>> {
  AzkarFavoritesNotifier() : super(const []) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_favoritesKey) ?? const [];
    // نحذف أي معرّف لم يعد موجوداً في البيانات.
    state = raw.where((id) => dhikrById(id) != null).toList();
  }

  bool contains(String id) => state.contains(id);

  Future<void> toggle(String id) async {
    state = contains(id)
        ? state.where((e) => e != id).toList()
        : [...state, id];
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_favoritesKey, state);
  }
}

final azkarFavoritesProvider =
    StateNotifierProvider<AzkarFavoritesNotifier, List<String>>(
  (ref) => AzkarFavoritesNotifier(),
);

// ---------------------------------------------------------- القائمة المخصصة
class CustomListState {
  const CustomListState({this.name = 'قائمتي', this.ids = const []});

  final String name;
  final List<String> ids;

  List<DhikrItem> get items =>
      ids.map(dhikrById).whereType<DhikrItem>().toList();
}

class CustomListNotifier extends StateNotifier<CustomListState> {
  CustomListNotifier() : super(const CustomListState()) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString(_customNameKey) ?? 'قائمتي';
    final ids = (prefs.getStringList(_customIdsKey) ?? const [])
        .where((id) => dhikrById(id) != null)
        .toList();
    state = CustomListState(name: name, ids: ids);
  }

  Future<void> save({required String name, required List<String> ids}) async {
    state = CustomListState(
      name: name.trim().isEmpty ? 'قائمتي' : name.trim(),
      ids: List.unmodifiable(ids),
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_customNameKey, state.name);
    await prefs.setStringList(_customIdsKey, state.ids);
  }

  Future<void> clear() => save(name: 'قائمتي', ids: const []);
}

final azkarCustomListProvider =
    StateNotifierProvider<CustomListNotifier, CustomListState>(
  (ref) => CustomListNotifier(),
);

// ------------------------------------------------------------- تقدم الأقسام
/// خريطة: معرّف القسم (أو favorites/custom) -> موضع وعدّاد محفوظان.
class AzkarProgressNotifier
    extends StateNotifier<Map<String, AzkarProgress>> {
  AzkarProgressNotifier() : super(const {}) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_progressKey);
    if (raw == null) return;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      state = data.map(
        (key, value) => MapEntry(
          key,
          AzkarProgress.fromJson(value as Map<String, dynamic>),
        ),
      );
    } catch (_) {
      // تقدم تالف: نتجاهله ونبدأ من الصفر.
    }
  }

  Future<void> save(String sessionId, AzkarProgress progress) async {
    state = {...state, sessionId: progress};
    await _persist();
  }

  /// عند إكمال القسم نمسح تقدمه حتى يبدأ من أوله في المرة التالية.
  Future<void> clear(String sessionId) async {
    if (!state.containsKey(sessionId)) return;
    state = {...state}..remove(sessionId);
    await _persist();
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _progressKey,
      jsonEncode(state.map((k, v) => MapEntry(k, v.toJson()))),
    );
  }
}

final azkarProgressProvider =
    StateNotifierProvider<AzkarProgressNotifier, Map<String, AzkarProgress>>(
  (ref) => AzkarProgressNotifier(),
);

// ------------------------------------------------------------ سجل الإكمال
class AzkarHistoryNotifier extends StateNotifier<List<CompletionRecord>> {
  AzkarHistoryNotifier() : super(const []) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_historyKey);
    if (raw == null) return;
    try {
      final data = jsonDecode(raw) as List<dynamic>;
      state = data
          .map((e) => CompletionRecord.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      // سجل تالف: نتجاهله.
    }
  }

  Future<void> add(CompletionRecord record) async {
    state = [record, ...state].take(maxHistoryRecords).toList();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _historyKey,
      jsonEncode(state.map((r) => r.toJson()).toList()),
    );
  }

  /// هل أُكمل هذا القسم اليوم؟
  bool completedToday(String categoryId, {DateTime? now}) {
    final today = now ?? DateTime.now();
    return state.any(
      (r) =>
          r.categoryId == categoryId &&
          r.completedAt.year == today.year &&
          r.completedAt.month == today.month &&
          r.completedAt.day == today.day,
    );
  }

  int get completedTodayCount {
    final today = DateTime.now();
    return state
        .where(
          (r) =>
              r.completedAt.year == today.year &&
              r.completedAt.month == today.month &&
              r.completedAt.day == today.day,
        )
        .length;
  }
}

final azkarHistoryProvider =
    StateNotifierProvider<AzkarHistoryNotifier, List<CompletionRecord>>(
  (ref) => AzkarHistoryNotifier(),
);

// --------------------------------------------------------------- حجم الخط
class AzkarFontSizeNotifier extends StateNotifier<double> {
  AzkarFontSizeNotifier() : super(24) {
    _load();
  }

  static const double min = 18;
  static const double max = 40;

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    state = (prefs.getDouble(_fontSizeKey) ?? 24).clamp(min, max);
  }

  Future<void> set(double value) async {
    state = value.clamp(min, max);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_fontSizeKey, state);
  }
}

final azkarFontSizeProvider =
    StateNotifierProvider<AzkarFontSizeNotifier, double>(
  (ref) => AzkarFontSizeNotifier(),
);

// --------------------------------------------------------------- التذكيرات
/// إعدادات تذكير الصباح/المساء محفوظة الآن؛
/// التفعيل الفعلي (إشعار مجدول) يأتي مع إشعارات المرحلة 6.
class AzkarRemindersNotifier extends StateNotifier<AzkarReminderSettings> {
  AzkarRemindersNotifier() : super(const AzkarReminderSettings()) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_remindersKey);
    if (raw == null) return;
    try {
      state = AzkarReminderSettings.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      // إعداد تالف: نرجع للافتراضي.
    }
  }

  Future<void> update(AzkarReminderSettings settings) async {
    state = settings;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_remindersKey, jsonEncode(settings.toJson()));
  }
}

final azkarRemindersProvider =
    StateNotifierProvider<AzkarRemindersNotifier, AzkarReminderSettings>(
  (ref) => AzkarRemindersNotifier(),
);
