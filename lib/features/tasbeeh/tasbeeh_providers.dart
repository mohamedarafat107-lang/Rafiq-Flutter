import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'tasbeeh_models.dart';

/// حالة السبحة المحفوظة محلياً (المرحلة الخامسة) في shared_preferences
/// بنفس نمط الأذكار: جلسات متعددة مستقلة، جلسة نشطة، سجل يومي،
/// وإعدادات اهتزاز/صوت. تعمل دون إنترنت وتبقى بعد إغلاق التطبيق.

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
  });

  final List<TasbeehSession> sessions;
  final String? activeId;
  final DailyLog dailyLog;
  final bool hapticsEnabled;
  final bool soundEnabled;
  final bool loaded;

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
  }) {
    return TasbeehState(
      sessions: sessions ?? this.sessions,
      activeId: activeId ?? this.activeId,
      dailyLog: dailyLog ?? this.dailyLog,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      soundEnabled: soundEnabled ?? this.soundEnabled,
      loaded: loaded ?? this.loaded,
    );
  }
}

class TasbeehNotifier extends StateNotifier<TasbeehState> {
  TasbeehNotifier() : super(const TasbeehState()) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    var sessions = <TasbeehSession>[];
    final rawSessions = prefs.getString(_sessionsKey);
    if (rawSessions != null) {
      try {
        final decoded = jsonDecode(rawSessions) as List<dynamic>;
        sessions = decoded
            .map((e) => TasbeehSession.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (_) {
        sessions = [];
      }
    }
    if (sessions.isEmpty) {
      // أول مرة: جلسة واحدة لكل ذكر جاهز بهدف 33.
      sessions = [
        for (final dhikr in presetDhikrs)
          TasbeehSession(id: dhikr.id, dhikrText: dhikr.text),
      ];
    }
    var dailyLog = <String, int>{};
    final rawLog = prefs.getString(_dailyLogKey);
    if (rawLog != null) {
      try {
        final decoded = jsonDecode(rawLog) as Map<String, dynamic>;
        dailyLog = decoded.map(
          (key, value) => MapEntry(key, (value as num).toInt()),
        );
      } catch (_) {
        dailyLog = {};
      }
    }
    state = TasbeehState(
      sessions: sessions,
      activeId: prefs.getString(_activeIdKey) ?? sessions.first.id,
      dailyLog: pruneDailyLog(dailyLog, DateTime.now()),
      hapticsEnabled: prefs.getBool(_hapticsKey) ?? true,
      soundEnabled: prefs.getBool(_soundKey) ?? false,
      loaded: true,
    );
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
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
    state = state.copyWith(activeId: id);
    _persist();
  }

  /// إضافة جلسة بذكر مخصص يكتبه المستخدم.
  void addCustomSession(String dhikrText, {int goal = 33}) {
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
    if (state.sessions.length <= 1) return;
    final remaining = state.sessions.where((s) => s.id != id).toList();
    state = state.copyWith(
      sessions: remaining,
      activeId:
          state.activeId == id ? remaining.first.id : state.activeId,
    );
    _persist();
  }

  void setGoal(int goal) {
    final active = state.active;
    if (active == null || goal <= 0) return;
    _replaceSession(active.copyWith(goal: goal));
    _persist();
  }

  /// تصفير عدّاد الجولة الحالية فقط (الإجمالي والسجل اليومي يبقيان).
  void resetCount() {
    final active = state.active;
    if (active == null) return;
    _replaceSession(active.copyWith(count: 0));
    _persist();
  }

  void setHaptics(bool enabled) {
    state = state.copyWith(hapticsEnabled: enabled);
    _persist();
  }

  void setSound(bool enabled) {
    state = state.copyWith(soundEnabled: enabled);
    _persist();
  }
}

final tasbeehProvider =
    StateNotifierProvider<TasbeehNotifier, TasbeehState>(
  (ref) => TasbeehNotifier(),
);
