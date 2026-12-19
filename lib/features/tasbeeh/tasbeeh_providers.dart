import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/utils/load_gate.dart';
import '../../core/utils/tolerant_json.dart';
import 'tasbeeh_models.dart';

/// حالة السبحة المحفوظة محلياً (المرحلة الخامسة) في shared_preferences
/// بنفس نمط الأذكار: جلسات متعددة مستقلة، جلسة نشطة، سجل يومي،
/// وإعدادات اهتزاز/صوت. تعمل دون إنترنت وتبقى بعد إغلاق التطبيق.
///
/// E6/E11 (بناء أ): `loaded` وحدها لم تكن حارساً كاملاً — الاهتزاز
/// والاختيار والإضافة قبل التحميل كانت تحفظ جلسات فارغة فوق
/// المحفوظة، وجذر جلسات تالف كان يصفّر كل شيء عند أول حفظ تالٍ.
/// الآن بوابة load_gate.dart نفسها: كتابات السبحة متزامنة بطبيعتها
/// (نقرة عدّ) فتُرفض قبل نجاح التحميل بدل أن تنتظر، والشاشة أصلاً
/// لا تعرض عدّاداً قبل `loaded`. فشل التحميل يبقي المحفوظ كما هو
/// ويظهر صادقاً في الشاشة. المفاتيح والصيغ كما هي بتاتاً.

const _sessionsKey = 'tasbeeh_sessions_v1';
const _activeIdKey = 'tasbeeh_active_id_v1';
const _dailyLogKey = 'tasbeeh_daily_log_v1';
const _hapticsKey = 'tasbeeh_haptics_v1';
const _soundKey = 'tasbeeh_sound_v1';

class TasbeehState {
  const TasbeehState({
    this.sessions = const [],
    this.activeId,
    this.dailyLog = const {},
    this.hapticsEnabled = true,
    this.soundEnabled = false,
    this.loaded = false,
    this.loadFailed = false,
  });

  final List<TasbeehSession> sessions;
  final String? activeId;
  final DailyLog dailyLog;
  final bool hapticsEnabled;
  final bool soundEnabled;
  final bool loaded;

  /// فشل تحميل المحفوظ: لا جلسات مخترعة ولا كتابة، ورسالة صادقة.
  final bool loadFailed;

  TasbeehSession? get active {
    for (final session in sessions) {
      if (session.id == activeId) return session;
    }
    return sessions.isEmpty ? null : sessions.first;
  }

  TasbeehState copyWith({
    List<TasbeehSession>? sessions,
    String? activeId,
    DailyLog? dailyLog,
    bool? hapticsEnabled,
    bool? soundEnabled,
    bool? loaded,
    bool? loadFailed,
  }) {
    return TasbeehState(
      sessions: sessions ?? this.sessions,
      activeId: activeId ?? this.activeId,
      dailyLog: dailyLog ?? this.dailyLog,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      soundEnabled: soundEnabled ?? this.soundEnabled,
      loaded: loaded ?? this.loaded,
      loadFailed: loadFailed ?? this.loadFailed,
    );
  }
}

class TasbeehNotifier extends StateNotifier<TasbeehState> with LoadGatedPrefs {
  TasbeehNotifier({PrefsLoader prefsLoader = defaultPrefsLoader})
      : super(const TasbeehState()) {
    startGatedLoad(prefsLoader, _load);
    loadReady.then((loaded) {
      if (!loaded && mounted) {
        state = state.copyWith(loadFailed: true);
      }
    });
  }

  Future<void> _load(SharedPreferences prefs) async {
    // كل المفاتيح تُقرأ قبل أي حالة: جذر جلسات أو سجل غير مقروء
    // فشل تحميل كامل، فلا يُحفظ نصف مقروء فوق المحفوظ كله.
    var sessions = <TasbeehSession>[];
    final rawSessions = prefsString(prefs, _sessionsKey);
    if (rawSessions != null) {
      final decoded = decodeJsonList(rawSessions);
      sessions = decoded
          .map(TasbeehSession.tryFromJson)
          .whereType<TasbeehSession>()
          .toList();
      if (decoded.isNotEmpty && sessions.isEmpty) {
        // جلسات حاضرة ولا واحدة مقروءة: بيانات لا نفهمها، لا
        // جلسات جاهزة تدهسها عند أول نقرة.
        throw const FormatException('جلسات سبحة حاضرة بلا جلسة مقروءة');
      }
    }
    if (sessions.isEmpty) {
      // أول مرة (أو قائمة فارغة لا تحمل شيئاً): جلسة لكل ذكر جاهز.
      sessions = [
        for (final dhikr in presetDhikrs)
          TasbeehSession(id: dhikr.id, dhikrText: dhikr.text),
      ];
    }
    var dailyLog = <String, int>{};
    final rawLog = prefsString(prefs, _dailyLogKey);
    if (rawLog != null) {
      dailyLog = dailyLogFromJson(decodeJsonMap(rawLog));
    }
    final activeRaw = prefs.get(_activeIdKey);
    state = TasbeehState(
      sessions: sessions,
      activeId: activeRaw is String ? activeRaw : sessions.first.id,
      dailyLog: pruneDailyLog(dailyLog, DateTime.now()),
      hapticsEnabled: prefsBool(prefs, _hapticsKey, true),
      soundEnabled: prefsBool(prefs, _soundKey, false),
      loaded: true,
    );
  }

  Future<void> _persist() async {
    // حارس أخير فوق حارس كل كتابة: لا حفظ أبداً بلا تحميل ناجح.
    if (!loadSucceeded) return;
    final prefs = gatedPrefs;
    await prefs.setString(
      _sessionsKey,
      jsonEncode([for (final s in state.sessions) s.toJson()]),
    );
    if (state.activeId != null) {
      await prefs.setString(_activeIdKey, state.activeId!);
    }
    await prefs.setString(_dailyLogKey, jsonEncode(state.dailyLog));
    await prefs.setBool(_hapticsKey, state.hapticsEnabled);
    await prefs.setBool(_soundKey, state.soundEnabled);
  }

  void _replaceSession(TasbeehSession updated) {
    state = state.copyWith(
      sessions: [
        for (final s in state.sessions) s.id == updated.id ? updated : s,
      ],
    );
  }

  /// ضغطة عدّ على الجلسة النشطة. ترجع true إن أكملت هذه الضغطة الهدف.
  bool increment() {
    if (!loadSucceeded) return false;
    final active = state.active;
    if (active == null) return false;
    final result = incrementSession(active);
    _replaceSession(result.session);
    state = state.copyWith(
      dailyLog: pruneDailyLog(
        addToDailyLog(state.dailyLog, DateTime.now()),
        DateTime.now(),
      ),
    );
    _persist();
    return result.justReachedGoal;
  }

  void selectSession(String id) {
    if (!loadSucceeded) return;
    state = state.copyWith(activeId: id);
    _persist();
  }

  /// إضافة جلسة بذكر مخصص يكتبه المستخدم.
  void addCustomSession(String dhikrText, {int goal = 33}) {
    if (!loadSucceeded) return;
    final text = dhikrText.trim();
    if (text.isEmpty) return;
    final id = 'custom_${DateTime.now().millisecondsSinceEpoch}';
    state = state.copyWith(
      sessions: [
        ...state.sessions,
        TasbeehSession(id: id, dhikrText: text, goal: goal),
      ],
      activeId: id,
    );
    _persist();
  }

  /// حذف جلسة (لا تُحذف آخر جلسة متبقية).
  void deleteSession(String id) {
    if (!loadSucceeded) return;
    if (state.sessions.length <= 1) return;
    final remaining = state.sessions.where((s) => s.id != id).toList();
    state = state.copyWith(
      sessions: remaining,
      activeId: state.activeId == id ? remaining.first.id : state.activeId,
    );
    _persist();
  }

  void setGoal(int goal) {
    if (!loadSucceeded) return;
    final active = state.active;
    if (active == null || goal <= 0) return;
    _replaceSession(active.copyWith(goal: goal));
    _persist();
  }

  /// تصفير عدّاد الجولة الحالية فقط (الإجمالي والسجل اليومي يبقيان).
  void resetCount() {
    if (!loadSucceeded) return;
    final active = state.active;
    if (active == null) return;
    _replaceSession(active.copyWith(count: 0));
    _persist();
  }

  void setHaptics(bool enabled) {
    if (!loadSucceeded) return;
    state = state.copyWith(hapticsEnabled: enabled);
    _persist();
  }

  void setSound(bool enabled) {
    if (!loadSucceeded) return;
    state = state.copyWith(soundEnabled: enabled);
    _persist();
  }
}

final tasbeehProvider = StateNotifierProvider<TasbeehNotifier, TasbeehState>(
  (ref) => TasbeehNotifier(),
);
