import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/utils/load_gate.dart';
import '../../core/utils/tolerant_json.dart';
import 'azkar_data.dart';
import 'azkar_models.dart';

/// حالة الأذكار المحفوظة محلياً (المرحلة الرابعة):
/// مفضلة، قائمة مخصصة، تقدم كل قسم، سجل إكمال، حجم خط، تذكيرات.
/// كلها في shared_preferences — دون إنترنت ودون مكتبات جديدة.
///
/// E6/E11 (بناء أ): كل Notifier هنا خلف بوابة تحميل واحدة
/// (load_gate.dart): لا كتابة قبل تحميل ناجح، والكتابة تُحسب من
/// الحالة بعد التحميل فلا يدهس تحميل متأخر فعلاً ولا يُفقد فعل،
/// وفشل التحميل نفسه لا يفتح البوابة أبداً — لا حالة فارغة أو
/// افتراضية فوق محفوظ لم يُقرأ. داخل جذر مقروء: حقل تالف لافتراضيه
/// وحده وعنصر تالف يُسقط وحده. المفاتيح والصيغ كما هي بتاتاً.

// المفاتيح والصيغ كما هي منذ المرحلة الرابعة — لا تغيير ولا ترحيل.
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
class AzkarFavoritesNotifier extends StateNotifier<List<String>>
    with LoadGatedPrefs {
  AzkarFavoritesNotifier({PrefsLoader prefsLoader = defaultPrefsLoader})
      : super(const []) {
    startGatedLoad(prefsLoader, _load);
  }

  Future<void> _load(SharedPreferences prefs) async {
    final raw = prefsStringList(prefs, _favoritesKey) ?? const [];
    // نحذف أي معرّف لم يعد موجوداً في البيانات (كما كان قائماً).
    state = raw.where((id) => dhikrById(id) != null).toList();
  }

  bool contains(String id) => state.contains(id);

  Future<void> toggle(String id) async {
    if (!await loadReady) return;
    state =
        contains(id) ? state.where((e) => e != id).toList() : [...state, id];
    await gatedPrefs.setStringList(_favoritesKey, state);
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

class CustomListNotifier extends StateNotifier<CustomListState>
    with LoadGatedPrefs {
  CustomListNotifier({PrefsLoader prefsLoader = defaultPrefsLoader})
      : super(const CustomListState()) {
    startGatedLoad(prefsLoader, _load);
  }

  Future<void> _load(SharedPreferences prefs) async {
    // الاسم والمعرّفات يُقرآن معاً قبل أي حالة: فشل أحدهما فشل
    // تحميل كامل، فلا تُكتب قائمة نصف مقروءة فوق المحفوظة.
    final name = prefsString(prefs, _customNameKey) ?? 'قائمتي';
    final ids = (prefsStringList(prefs, _customIdsKey) ?? const [])
        .where((id) => dhikrById(id) != null)
        .toList();
    state = CustomListState(name: name, ids: ids);
  }

  Future<void> save({required String name, required List<String> ids}) async {
    if (!await loadReady) return;
    state = CustomListState(
      name: name.trim().isEmpty ? 'قائمتي' : name.trim(),
      ids: List.unmodifiable(ids),
    );
    await gatedPrefs.setString(_customNameKey, state.name);
    await gatedPrefs.setStringList(_customIdsKey, state.ids);
  }

  Future<void> clear() => save(name: 'قائمتي', ids: const []);
}

final azkarCustomListProvider =
    StateNotifierProvider<CustomListNotifier, CustomListState>(
  (ref) => CustomListNotifier(),
);

// ------------------------------------------------------------- تقدم الأقسام
/// خريطة: معرّف القسم (أو favorites/custom) -> موضع وعدّاد محفوظان.
class AzkarProgressNotifier extends StateNotifier<Map<String, AzkarProgress>>
    with LoadGatedPrefs {
  AzkarProgressNotifier({PrefsLoader prefsLoader = defaultPrefsLoader})
      : super(const {}) {
    startGatedLoad(prefsLoader, _load);
  }

  Future<void> _load(SharedPreferences prefs) async {
    final raw = prefsString(prefs, _progressKey);
    if (raw == null) return;
    // قسم تالف يُسقط وحده وباقي الأقسام كما هي؛ الجذر غير المقروء
    // وحده فشل تحميل يحفظ الأصل كله.
    final progress = <String, AzkarProgress>{};
    for (final entry in decodeJsonMap(raw).entries) {
      final parsed = AzkarProgress.tryFromJson(entry.value);
      if (parsed != null) progress[entry.key] = parsed;
    }
    state = progress;
  }

  Future<void> save(String sessionId, AzkarProgress progress) async {
    if (!await loadReady) return;
    state = {...state, sessionId: progress};
    await _persist();
  }

  /// عند إكمال القسم نمسح تقدمه حتى يبدأ من أوله في المرة التالية.
  Future<void> clear(String sessionId) async {
    if (!await loadReady) return;
    if (!state.containsKey(sessionId)) return;
    state = {...state}..remove(sessionId);
    await _persist();
  }

  Future<void> _persist() async {
    await gatedPrefs.setString(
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
class AzkarHistoryNotifier extends StateNotifier<List<CompletionRecord>>
    with LoadGatedPrefs {
  AzkarHistoryNotifier({PrefsLoader prefsLoader = defaultPrefsLoader})
      : super(const []) {
    startGatedLoad(prefsLoader, _load);
  }

  Future<void> _load(SharedPreferences prefs) async {
    final raw = prefsString(prefs, _historyKey);
    if (raw == null) return;
    state = decodeJsonList(raw)
        .map(CompletionRecord.tryFromJson)
        .whereType<CompletionRecord>()
        .toList();
  }

  Future<void> add(CompletionRecord record) async {
    if (!await loadReady) return;
    state = [record, ...state].take(maxHistoryRecords).toList();
    await gatedPrefs.setString(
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
class AzkarFontSizeNotifier extends StateNotifier<double> with LoadGatedPrefs {
  AzkarFontSizeNotifier({PrefsLoader prefsLoader = defaultPrefsLoader})
      : super(24) {
    startGatedLoad(prefsLoader, _load);
  }

  static const double min = 18;
  static const double max = 40;

  Future<void> _load(SharedPreferences prefs) async {
    state = (prefsDouble(prefs, _fontSizeKey) ?? 24).clamp(min, max);
  }

  Future<void> set(double value) async {
    if (!await loadReady) return;
    state = value.clamp(min, max);
    await gatedPrefs.setDouble(_fontSizeKey, state);
  }

  /// تكبير/تصغير نسبي من الحجم المحمَّل لا من لقطة واجهة قبل التحميل.
  Future<void> adjustBy(double delta) async {
    if (!await loadReady) return;
    state = (state + delta).clamp(min, max);
    await gatedPrefs.setDouble(_fontSizeKey, state);
  }
}

final azkarFontSizeProvider =
    StateNotifierProvider<AzkarFontSizeNotifier, double>(
  (ref) => AzkarFontSizeNotifier(),
);

// --------------------------------------------------------------- التذكيرات
/// إعدادات تذكير الصباح/المساء محفوظة الآن؛
/// التفعيل الفعلي (إشعار مجدول) يأتي مع إشعارات المرحلة 6.
class AzkarRemindersNotifier extends StateNotifier<AzkarReminderSettings>
    with LoadGatedPrefs {
  AzkarRemindersNotifier({PrefsLoader prefsLoader = defaultPrefsLoader})
      : super(const AzkarReminderSettings()) {
    startGatedLoad(prefsLoader, _load);
  }

  Future<void> _load(SharedPreferences prefs) async {
    final raw = prefsString(prefs, _remindersKey);
    if (raw == null) return;
    state = AzkarReminderSettings.fromJson(decodeJsonMap(raw));
  }

  /// التغيير دالة على الحالة **بعد** التحميل لا لقطة مطلقة من
  /// الواجهة: مفتاح يُقلب قبل وصول المحفوظ كان سيحمل افتراضيات
  /// الطرف الآخر ويدهس أوقاته رغم البوابة.
  Future<void> update(
    AzkarReminderSettings Function(AzkarReminderSettings current) change,
  ) async {
    if (!await loadReady) return;
    state = change(state);
    await gatedPrefs.setString(_remindersKey, jsonEncode(state.toJson()));
  }
}

final azkarRemindersProvider =
    StateNotifierProvider<AzkarRemindersNotifier, AzkarReminderSettings>(
  (ref) => AzkarRemindersNotifier(),
);
