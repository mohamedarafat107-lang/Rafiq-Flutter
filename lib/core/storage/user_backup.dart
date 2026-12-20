import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:shared_preferences/shared_preferences.dart';

/// نسخة يدوية دنيا من بيانات المستخدم: نص JSON واحد قابل للنسخ
/// واللصق، بلا واجهة وبلا مكتبات جديدة (مفتاحها الداخلي الوحيد
/// جورنال استيراد مؤقت، لا يحمل حالة مستخدم قائمة ولا يُصدَّر
/// أبداً). سجلات المستخدم الجديدة تدخل القائمة البيضاء مع حزمتها
/// نفسها — مفاتيح رمضان الأربعة أحدثها — وحارس المصدر يفشل إن
/// شُحن مفتاح خارجها صامتاً. نسخة أقدم بلا مفاتيح جديدة تُستورَد
/// كما هي ولا تمسح الجديد على الجهاز، وجورنال الإصدار السابق
/// مقبول بمجموعته الكاملة وحدها.
///
/// القواعد الحاكمة:
/// - قائمة بيضاء مغلقة بمفاتيح بيانات المستخدم القائمة وأنواعها
///   فقط. كاش القرآن والمواقيت، مزامنة الإشعارات، الويدجت،
///   والأذونات لا تُصدَّر ولا تُستورَد أبداً: كلها قابلة لإعادة
///   البناء على الجهاز، ونقلها قد ينقل حالة قديمة أو خاطئة.
/// - مفتاح غائب يبقى غائباً في النسخة. قيمة بنوع خاطئ على الجهاز
///   (أو نص JSON غير قابل للفك، أو عدد غير منتهٍ) لا تُصدَّر
///   وتُذكر في نتيجة التصدير، حتى لا ننتج نسخة ترفضها قواعد
///   الاستيراد نفسها ولا ننقل تلفاً لجهاز آخر.
/// - الاستيراد يتحقق كاملاً قبل أي كتابة (التطبيق، الإصدار،
///   بصمة التلف، القائمة البيضاء، الأنواع، فكّ سلاسل JSON)؛
///   أي فشل = صفر كتابات.
/// - مفاتيح غائبة في النسخة لا تُحذف من الجهاز: الاستيراد لا
///   يمسح ما لا يعرفه. نسخة قديمة من قبل ما يبني المستخدم
///   سبحته مثلاً لا تمحو سبحة اليوم.
/// - ذرية منطقية بجورنال: لقطة كاملة لما قبل الاستيراد (القائمة
///   البيضاء كلها، بأنواعها الفعلية على الجهاز ولو خاطئة، والغائب
///   غائباً صراحة) تُكتب وتُنتظَر قبل أول كتابة بيانات، ثم
///   التطبيق، ثم حذف الجورنال بعد النجاح وحده. قتل التطبيق في
///   المنتصف يترك الجورنال، و[recoverPendingImport] عند الإقلاع
///   تسترجع اللقطة كاملة. فشل كتابة أثناء التطبيق = استرجاع فوري.
/// - بصمة CRC-32 بـDart خالص لكشف التلف والقصّ في النسخ واللصق،
///   لا أمن: من يعدّل النص عمداً يستطيع إعادة حسابها، لذلك
///   القائمة البيضاء والأنواع تُفحص دائماً بصرف النظر عنها.
/// - التحقق هنا بنيوي لا دلالي: نص JSON قابل للفك يمر، ومعنى
///   حقوله (موقع مستحيل، حقل تالف) مسؤولية محمّلات الميزات
///   المتسامحة القائمة (tolerant_json وload_gate)، لا نكرر
///   قواعدها هنا ولا نخترع نطاقات جديدة لحجم خط ونحوه.
/// - لا رمي في الواجهة العامة: كل فشل متوقع نتيجة مهيكلة بخطأ
///   عربي واضح يصلح للعرض كما هو.
///
/// حدّ صادق للذرية: SharedPreferences لا يعطي معاملة ولا fsync
/// مضموناً من Dart؛ «الكتابة نجحت» هنا تعني أن المنصة قبلتها
/// (Future أكمل بـtrue). انقطاع طاقة فعلي لحظة الكتابة على
/// القرص خارج ما تستطيع هذه الطبقة إثباته، والجورنال يغطي قتل
/// التطبيق والفشل المرئي لا تلف نظام الملفات نفسه.

/// معرّف التطبيق في مظروف النسخة.
const String userBackupAppId = 'rafiq';

/// إصدار صيغة النسخة الحالي، وهو الوحيد المدعوم استيراداً.
const int userBackupVersion = 1;

/// مفتاح جورنال الاستيراد الداخلي. مؤقت: حاضر فقط أثناء استيراد
/// لم يكتمل، وليس من القائمة البيضاء فلا يُصدَّر ولا يُستورَد.
const String userBackupJournalKey = 'user_backup_import_journal_v1';

enum _Kind {
  jsonString,
  freeString,
  doubleValue,
  intValue,
  stringList,
  boolValue,
}

/// القائمة البيضاء بترتيب ثابت (ترتيب التطبيق عند الاستيراد).
/// النصوص الحرة وحدها azkar_custom_name_v1 وtasbeeh_active_id_v1؛
/// بقية النصوص JSON يجب أن تُفك.
const Map<String, _Kind> _whitelist = {
  'prayer_settings_v1': _Kind.jsonString,
  'prayer_settings_v1_shadow': _Kind.jsonString,
  'quran_last_position_v1': _Kind.jsonString,
  'quran_favorites_v1': _Kind.jsonString,
  'quran_font_size_v1': _Kind.doubleValue,
  'azkar_favorites_v1': _Kind.stringList,
  'azkar_custom_name_v1': _Kind.freeString,
  'azkar_custom_ids_v1': _Kind.stringList,
  'azkar_progress_v1': _Kind.jsonString,
  'azkar_history_v1': _Kind.jsonString,
  'azkar_font_size_v1': _Kind.doubleValue,
  'azkar_reminders_v1': _Kind.jsonString,
  'tasbeeh_sessions_v1': _Kind.jsonString,
  'tasbeeh_active_id_v1': _Kind.freeString,
  'tasbeeh_daily_log_v1': _Kind.jsonString,
  'tasbeeh_haptics_v1': _Kind.boolValue,
  'tasbeeh_sound_v1': _Kind.boolValue,
  // رمضان (حزمة الأساس): ضبط رؤية صحيح، وخانتا سجل الختمة المحمي
  // نصا JSON بمظروفهما وبصمتهما كما هما، ومؤشره نص حر ('a'/'b').
  // الخانتان معاً لا النشطة وحدها: النسخة تحمل آخر نسخة صالحة
  // احتياطية أيضاً، واسترجاعها يعيد المخزن لحالته بتاتاً. معنى
  // المظروف ونطاقه مسؤولية المخزن المحمي عند القراءة، لا هنا.
  'ramadan_sighting_offset_v1': _Kind.intValue,
  'ramadan_khatma_record.slot_a': _Kind.jsonString,
  'ramadan_khatma_record.slot_b': _Kind.jsonString,
  'ramadan_khatma_record.pointer': _Kind.freeString,
};

/// مفاتيح أضافتها حزمة رمضان بعد 2.0.19، لقبول جورنال استيراد
/// كتبه الإصدار السابق (17 مفتاحاً) دون إضعاف صرامة الجورنال:
/// المقبول إما القائمة الحالية كاملة وإما سابقتها كاملة، لا أي
/// مجموعة ناقصة. جورنال قديم لم يلمس مفاتيح لم يعرفها، فاسترجاع
/// مفاتيحه وحدها هو الصحيح.
const Set<String> _ramadanKeys = {
  'ramadan_sighting_offset_v1',
  'ramadan_khatma_record.slot_a',
  'ramadan_khatma_record.slot_b',
  'ramadan_khatma_record.pointer',
};

/// مفاتيح بيانات المستخدم التي تنقلها النسخة، للعرض أو الفحص.
const List<String> userBackupKeys = [
  'prayer_settings_v1',
  'prayer_settings_v1_shadow',
  'quran_last_position_v1',
  'quran_favorites_v1',
  'quran_font_size_v1',
  'azkar_favorites_v1',
  'azkar_custom_name_v1',
  'azkar_custom_ids_v1',
  'azkar_progress_v1',
  'azkar_history_v1',
  'azkar_font_size_v1',
  'azkar_reminders_v1',
  'tasbeeh_sessions_v1',
  'tasbeeh_active_id_v1',
  'tasbeeh_daily_log_v1',
  'tasbeeh_haptics_v1',
  'tasbeeh_sound_v1',
  'ramadan_sighting_offset_v1',
  'ramadan_khatma_record.slot_a',
  'ramadan_khatma_record.slot_b',
  'ramadan_khatma_record.pointer',
];

/// مفتاح حاضر على الجهاز لم يُصدَّر، وسبب عربي واضح.
class UserBackupSkippedKey {
  const UserBackupSkippedKey(this.key, this.reason);

  final String key;
  final String reason;
}

/// نتيجة التصدير: النص الجاهز للنسخ وما دخله وما تُرك ولماذا.
class UserBackupExportResult {
  const UserBackupExportResult({
    required this.text,
    required this.createdAt,
    required this.exportedKeys,
    required this.skipped,
  });

  /// مظروف JSON كامل في نص واحد.
  final String text;

  /// وقت إنشاء النسخة (UTC كما في النص).
  final DateTime createdAt;
  final List<String> exportedKeys;
  final List<UserBackupSkippedKey> skipped;

  int get keyCount => exportedKeys.length;
}

/// فحص نسخة ملصوقة دون أي كتابة، لشاشة تأكيد قبل الاستيراد.
class UserBackupInspection {
  const UserBackupInspection({
    required this.ok,
    this.createdAt,
    this.keys = const [],
    this.error,
  });

  final bool ok;

  /// تاريخ النسخة كما في مظروفها، عند نجاح الفحص.
  final DateTime? createdAt;
  final List<String> keys;

  /// خطأ عربي واضح عند الفشل، يصلح للعرض كما هو.
  final String? error;

  int get keyCount => keys.length;
}

/// نتيجة الاستيراد. عند الفشل إما صفر كتابات (فحص) أو استرجاع
/// كامل لما قبل الاستيراد (فشل أثناء التطبيق)، والخطأ يقول أيّهما.
class UserBackupImportResult {
  const UserBackupImportResult({
    required this.ok,
    this.createdAt,
    this.importedKeys = const [],
    this.error,
  });

  final bool ok;
  final DateTime? createdAt;
  final List<String> importedKeys;
  final String? error;

  int get keyCount => importedKeys.length;
}

/// نتيجة استرجاع استيراد لم يكتمل عند الإقلاع.
class UserBackupRecoveryResult {
  const UserBackupRecoveryResult({
    required this.ok,
    required this.recovered,
    this.error,
  });

  /// false تعني أن جورنالاً حاضراً لم يُسترجَع وبقي مكانه
  /// (لا يُحذف أبداً قبل استرجاع ناجح)، والخطأ يشرح.
  final bool ok;

  /// هل كان هناك استيراد معلّق واسترجعت لقطته فعلاً.
  final bool recovered;
  final String? error;
}

// ------------------------------------------------------------------
// التصدير
// ------------------------------------------------------------------

/// يبني نص النسخة من [prefs] كما هو الآن، بلا أي كتابة.
/// [now] للاختبار؛ الافتراضي وقت الجهاز، ويُحفظ UTC في النص.
/// نسخة بصفر مفاتيح ممكنة (جهاز جديد) لكن استيرادها مرفوض
/// عمداً، فعلى الواجهة فحص [UserBackupExportResult.keyCount].
UserBackupExportResult exportUserBackup(
  SharedPreferences prefs, {
  DateTime? now,
}) {
  final createdAt = (now ?? DateTime.now()).toUtc();
  final entries = <String, Object?>{};
  final exported = <String>[];
  final skipped = <UserBackupSkippedKey>[];

  for (final entry in _whitelist.entries) {
    final key = entry.key;
    if (!prefs.containsKey(key)) continue; // الغائب يبقى غائباً.
    final raw = prefs.get(key);
    final (value, problem) = _checkedDeviceValue(entry.value, raw);
    if (problem != null) {
      skipped.add(UserBackupSkippedKey(key, problem));
      continue;
    }
    entries[key] = value;
    exported.add(key);
  }

  final createdAtIso = createdAt.toIso8601String();
  final envelope = <String, Object?>{
    'app': userBackupAppId,
    'backupVersion': userBackupVersion,
    'createdAtIso': createdAtIso,
    'checksum': _checksum(
      app: userBackupAppId,
      backupVersion: userBackupVersion,
      createdAtIso: createdAtIso,
      entries: entries,
    ),
    'entries': _sortedByKey(entries),
  };
  return UserBackupExportResult(
    text: jsonEncode(envelope),
    createdAt: createdAt,
    exportedKeys: List.unmodifiable(exported),
    skipped: List.unmodifiable(skipped),
  );
}

/// قيمة جهاز صالحة للتصدير بنوعها المعلن بالضبط، أو سبب تركها.
/// النوع صارم على الجهاز (عدد صحيح مكان حجم خط عشري نوع خاطئ):
/// ما كتبه التطبيق نفسه بأنواعه، وغيره تلف لا نخمّن معناه.
(Object?, String?) _checkedDeviceValue(_Kind kind, Object? raw) {
  switch (kind) {
    case _Kind.jsonString:
      if (raw is! String) return (null, 'نوعه على الجهاز ليس نصاً');
      if (!_decodes(raw)) return (null, 'نصه المحفوظ غير قابل للقراءة');
      return (raw, null);
    case _Kind.freeString:
      return raw is String ? (raw, null) : (null, 'نوعه على الجهاز ليس نصاً');
    case _Kind.doubleValue:
      if (raw is! double) return (null, 'نوعه على الجهاز ليس عدداً عشرياً');
      if (!raw.isFinite) return (null, 'قيمته على الجهاز غير منتهية');
      return (raw, null);
    case _Kind.intValue:
      return raw is int
          ? (raw, null)
          : (null, 'نوعه على الجهاز ليس عدداً صحيحاً');
    case _Kind.stringList:
      final list = _asStringList(raw);
      return list != null
          ? (list, null)
          : (null, 'نوعه على الجهاز ليس قائمة نصوص');
    case _Kind.boolValue:
      return raw is bool
          ? (raw, null)
          : (null, 'نوعه على الجهاز ليس قيمة منطقية');
  }
}

bool _decodes(String text) {
  try {
    jsonDecode(text);
    return true;
  } on FormatException {
    return false;
  }
}

List<String>? _asStringList(Object? raw) {
  if (raw is! List) return null;
  final list = <String>[];
  for (final item in raw) {
    if (item is! String) return null;
    list.add(item);
  }
  return list;
}

// ------------------------------------------------------------------
// الفحص المشترك: لا كتابة قبل نجاحه كاملاً
// ------------------------------------------------------------------

class _Validated {
  const _Validated(this.createdAt, this.entries);

  final DateTime createdAt;

  /// قيم مطبّعة بأنواع القائمة البيضاء، بترتيبها الثابت.
  final Map<String, Object> entries;
}

UserBackupInspection inspectUserBackup(String text) {
  final (validated, error) = _validate(text);
  if (validated == null) {
    return UserBackupInspection(ok: false, error: error);
  }
  return UserBackupInspection(
    ok: true,
    createdAt: validated.createdAt,
    keys: List.unmodifiable(validated.entries.keys),
  );
}

(_Validated?, String?) _validate(String text) {
  var cleaned = text.trim();
  if (cleaned.startsWith('\uFEFF')) cleaned = cleaned.substring(1).trim();
  if (cleaned.isEmpty) return (null, 'لا يوجد نص نسخة للصقه.');

  final Object? decoded;
  try {
    decoded = jsonDecode(cleaned);
  } on FormatException {
    return (
      null,
      'النص الملصوق ليس نسخة كاملة: يبدو مقطوعاً أو تغيّر أثناء '
          'النسخ. انسخ النسخة كلها من أولها لآخرها وحاول مرة أخرى.',
    );
  }
  if (decoded is! Map<String, dynamic>) {
    return (null, 'النص الملصوق ليس نسخة من رفيق.');
  }
  if (decoded['app'] != userBackupAppId) {
    return (null, 'النص الملصوق ليس نسخة من رفيق.');
  }

  final version = decoded['backupVersion'];
  if (version is! int || version < 1) {
    return (null, 'إصدار النسخة غير مفهوم، فلم يُستورَد شيء.');
  }
  if (version > userBackupVersion) {
    return (
      null,
      'هذه النسخة من إصدار أحدث من التطبيق على هذا الجهاز. '
          'حدّث رفيق أولاً ثم استوردها، فلم يُستورَد شيء الآن.',
    );
  }

  final createdAtIso = decoded['createdAtIso'];
  final createdAt =
      createdAtIso is String ? DateTime.tryParse(createdAtIso) : null;
  if (createdAtIso is! String || createdAt == null) {
    return (null, 'تاريخ النسخة غير مفهوم، فلم يُستورَد شيء.');
  }

  final rawEntries = decoded['entries'];
  if (rawEntries is! Map<String, dynamic>) {
    return (null, 'النسخة بلا بيانات مفهومة، فلم يُستورَد شيء.');
  }

  // البصمة على المحتوى كما وصل (قبل أي تطبيع)، بمفاتيح مرتبة
  // حتى لا يهم ترتيب JSON. حقول مظروف زائدة تُتجاهل؛ البصمة
  // تغطي المعروفة وحدها، والقائمة البيضاء بعدها هي الحارس.
  final checksum = decoded['checksum'];
  final expected = _checksum(
    app: userBackupAppId,
    backupVersion: version,
    createdAtIso: createdAtIso,
    entries: rawEntries,
  );
  if (checksum is! String || checksum != expected) {
    return (
      null,
      'النسخة تالفة أو ناقصة: بصمتها لا تطابق محتواها. '
          'لم يتغيّر شيء على الجهاز؛ انسخها من جديد كاملة.',
    );
  }

  if (rawEntries.isEmpty) {
    return (null, 'النسخة فارغة: لا بيانات مستخدم فيها لاستيرادها.');
  }
  for (final key in rawEntries.keys) {
    if (!_whitelist.containsKey(key)) {
      // رفض كامل لا تجاهل صامت: نسخة بمفتاح لا نعرفه ليست من
      // هذا الإصدار كما تدّعي، وصفر كتابات أأمن من نصف ثقة.
      return (
        null,
        'النسخة تحمل بيانات لا يعرفها هذا الإصدار ($key)، '
            'فلم يُستورَد شيء.',
      );
    }
  }

  final entries = <String, Object>{};
  for (final entry in _whitelist.entries) {
    if (!rawEntries.containsKey(entry.key)) continue;
    final (value, problem) =
        _checkedBackupValue(entry.value, rawEntries[entry.key]);
    if (problem != null) {
      return (
        null,
        'قيمة ${entry.key} في النسخة $problem، فلم يُستورَد شيء.',
      );
    }
    entries[entry.key] = value!;
  }
  return (_Validated(createdAt, entries), null);
}

/// قيمة نسخة بنوع مفتاحها. العدد العشري وحده يقبل صحيحاً في JSON
/// (24 مكان 24.0): JSON لا يفرّق دلالياً، والبصمة فُحصت قبلها
/// على النص كما وصل؛ يُطبَّع عشرياً عند الكتابة.
(Object?, String?) _checkedBackupValue(_Kind kind, Object? raw) {
  switch (kind) {
    case _Kind.jsonString:
      if (raw is! String) return (null, 'ليست نصاً');
      if (!_decodes(raw)) return (null, 'نص غير قابل للقراءة');
      return (raw, null);
    case _Kind.freeString:
      return raw is String ? (raw, null) : (null, 'ليست نصاً');
    case _Kind.doubleValue:
      if (raw is! num || !raw.isFinite) return (null, 'ليست عدداً منتهياً');
      return (raw.toDouble(), null);
    case _Kind.intValue:
      // صارم: 1.0 في JSON ليست ما يكتبه التطبيق لضبط أيام،
      // ونطاق القيمة مسؤولية قارئ الميزة لا الفحص البنيوي.
      return raw is int ? (raw, null) : (null, 'ليست عدداً صحيحاً');
    case _Kind.stringList:
      final list = _asStringList(raw);
      return list != null ? (list, null) : (null, 'ليست قائمة نصوص');
    case _Kind.boolValue:
      return raw is bool ? (raw, null) : (null, 'ليست قيمة منطقية');
  }
}

// ------------------------------------------------------------------
// الجورنال واللقطة
// ------------------------------------------------------------------

/// قيمة جهاز بنوعها الفعلي، أو غياب صريح. اللقطة تحفظ حتى النوع
/// الخاطئ كما هو: الاسترجاع يعيد الجهاز لما كان، لا لما نتمناه.
class _Typed {
  const _Typed(this.type, [this.value]);

  /// absent | string | double | int | bool | stringList
  final String type;
  final Object? value;
}

_Typed? _snapshotValue(SharedPreferences prefs, String key) {
  if (!prefs.containsKey(key)) return const _Typed('absent');
  final raw = prefs.get(key);
  if (raw is String) return _Typed('string', raw);
  if (raw is double) return _Typed('double', raw);
  if (raw is int) return _Typed('int', raw);
  if (raw is bool) return _Typed('bool', raw);
  final list = _asStringList(raw);
  if (list != null) return _Typed('stringList', list);
  return null; // نوع لا تكتبه SharedPreferences أصلاً.
}

/// لقطة القائمة البيضاء كلها، أو null إن تعذّر تمثيل قيمة حاضرة
/// (عندها لا استيراد: لا نكتب فوق ما لا نستطيع إرجاعه).
Map<String, _Typed>? _snapshot(SharedPreferences prefs) {
  final snapshot = <String, _Typed>{};
  for (final key in _whitelist.keys) {
    final value = _snapshotValue(prefs, key);
    if (value == null) return null;
    snapshot[key] = value;
  }
  return snapshot;
}

String _encodeJournal(Map<String, _Typed> snapshot) {
  return jsonEncode({
    'journalVersion': 1,
    'startedAtIso': DateTime.now().toUtc().toIso8601String(),
    'snapshot': {
      for (final entry in snapshot.entries)
        entry.key: {
          't': entry.value.type,
          if (entry.value.type != 'absent')
            // العشري نصاً في الجورنال: JSON لا يحمل NaN/لانهاية،
            // وdouble.toString في Dart يعود بالبتات نفسها عند الفك.
            'v': entry.value.type == 'double'
                ? (entry.value.value! as double).toString()
                : entry.value.value,
        },
    },
  });
}

/// فكّ جورنال صارم: أي انحراف عن الصيغة أو مفتاح خارج القائمة
/// البيضاء أو نقص مفتاح منها = null، والجورنال يبقى مكانه.
Map<String, _Typed>? _decodeJournal(Object? raw) {
  if (raw is! String) return null;
  final Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return null;
  }
  if (decoded is! Map<String, dynamic>) return null;
  if (decoded['journalVersion'] != 1) return null;
  final rawSnapshot = decoded['snapshot'];
  if (rawSnapshot is! Map<String, dynamic>) return null;
  // القائمة الحالية كاملة، أو سابقتها قبل مفاتيح رمضان كاملة
  // (جورنال 2.0.19 معلّق عبر تحديث) — لا مجموعة ناقصة أخرى.
  final keys = rawSnapshot.keys.toSet();
  final legacy = _whitelist.keys.toSet().difference(_ramadanKeys);
  final List<String> expected;
  if (keys.length == _whitelist.length && keys.containsAll(_whitelist.keys)) {
    expected = _whitelist.keys.toList();
  } else if (keys.length == legacy.length && keys.containsAll(legacy)) {
    expected = [
      for (final key in _whitelist.keys)
        if (legacy.contains(key)) key,
    ];
  } else {
    return null;
  }

  final snapshot = <String, _Typed>{};
  for (final key in expected) {
    final item = rawSnapshot[key];
    if (item is! Map<String, dynamic>) return null;
    final type = item['t'];
    final value = item['v'];
    switch (type) {
      case 'absent':
        snapshot[key] = const _Typed('absent');
      case 'string':
        if (value is! String) return null;
        snapshot[key] = _Typed('string', value);
      case 'double':
        final parsed = value is String ? double.tryParse(value) : null;
        if (parsed == null) return null;
        snapshot[key] = _Typed('double', parsed);
      case 'int':
        if (value is! int) return null;
        snapshot[key] = _Typed('int', value);
      case 'bool':
        if (value is! bool) return null;
        snapshot[key] = _Typed('bool', value);
      case 'stringList':
        final list = _asStringList(value);
        if (list == null) return null;
        snapshot[key] = _Typed('stringList', list);
      default:
        return null;
    }
  }
  return snapshot;
}

/// بوابة كتابة للاختبار فقط: تستطيع إفشال كتابة بعينها دون
/// تنفيذها. الإنتاج ينفّذ مباشرة.
typedef _WriteGate = Future<bool> Function(
  String key,
  Future<bool> Function() perform,
);

Future<bool> _directGate(String key, Future<bool> Function() perform) =>
    perform();

Future<bool> _writeTyped(
  SharedPreferences prefs,
  String key,
  _Typed typed,
  _WriteGate gate,
) async {
  try {
    return await gate(key, () {
      switch (typed.type) {
        case 'absent':
          return prefs.remove(key);
        case 'string':
          return prefs.setString(key, typed.value! as String);
        case 'double':
          return prefs.setDouble(key, typed.value! as double);
        case 'int':
          return prefs.setInt(key, typed.value! as int);
        case 'bool':
          return prefs.setBool(key, typed.value! as bool);
        default:
          return prefs.setStringList(key, typed.value! as List<String>);
      }
    });
  } catch (_) {
    return false; // رمي المنصة فشل كتابة، لا استثناء يهرب للواجهة.
  }
}

Future<bool> _restore(
  SharedPreferences prefs,
  Map<String, _Typed> snapshot,
  _WriteGate gate,
) async {
  var allOk = true;
  // لا توقف عند أول فشل: استرجاع ما يمكن خير من ترك الباقي
  // نصف مستورَد، والجورنال باقٍ للمحاولة القادمة إن فشل شيء.
  for (final entry in snapshot.entries) {
    if (!await _writeTyped(prefs, entry.key, entry.value, gate)) {
      allOk = false;
    }
  }
  return allOk;
}

Future<bool> _removeJournal(SharedPreferences prefs, _WriteGate gate) async {
  try {
    return await gate(
        userBackupJournalKey,
        () => prefs.remove(
              userBackupJournalKey,
            ));
  } catch (_) {
    return false;
  }
}

// ------------------------------------------------------------------
// الاستيراد والاسترجاع
// ------------------------------------------------------------------

/// يستورد نص نسخة بعد فحص كامل. جورنال معلّق من استيراد سابق
/// يُسترجَع أولاً (لا تُكتب لقطة فوق لقطة)؛ فإن تعذّر، لا استيراد.
/// المفاتيح الغائبة في النسخة تبقى على الجهاز كما هي.
Future<UserBackupImportResult> importUserBackup(
  SharedPreferences prefs,
  String text,
) =>
    _import(prefs, text, _directGate);

Future<UserBackupImportResult> _import(
  SharedPreferences prefs,
  String text,
  _WriteGate gate,
) async {
  final (validated, error) = _validate(text);
  if (validated == null) {
    return UserBackupImportResult(ok: false, error: error);
  }

  final pending = await _recover(prefs, gate);
  if (!pending.ok) {
    return UserBackupImportResult(
      ok: false,
      error: 'هناك استيراد سابق لم يكتمل ولم ينجح استرجاعه بعد، '
              'فلم يبدأ استيراد جديد. ${pending.error ?? ''}'
          .trim(),
    );
  }

  final snapshot = _snapshot(prefs);
  if (snapshot == null) {
    return const UserBackupImportResult(
      ok: false,
      error: 'على الجهاز قيمة محفوظة لا يمكن أخذ لقطة أمان منها، '
          'فلم يُستورَد شيء حمايةً لبياناتك.',
    );
  }

  bool journalWritten;
  try {
    journalWritten = await gate(
      userBackupJournalKey,
      () => prefs.setString(userBackupJournalKey, _encodeJournal(snapshot)),
    );
  } catch (_) {
    journalWritten = false;
  }
  if (!journalWritten) {
    return const UserBackupImportResult(
      ok: false,
      error: 'لم تنجح كتابة لقطة الأمان قبل الاستيراد، '
          'فلم يتغيّر شيء على الجهاز.',
    );
  }

  var applied = true;
  for (final entry in validated.entries.entries) {
    final value = entry.value;
    final typed = switch (value) {
      String() => _Typed('string', value),
      double() => _Typed('double', value),
      int() => _Typed('int', value),
      bool() => _Typed('bool', value),
      List<String>() => _Typed('stringList', value),
      _ => const _Typed('absent'), // لا يصل: الفحص طبّع الأنواع.
    };
    if (!await _writeTyped(prefs, entry.key, typed, gate)) {
      applied = false;
      break;
    }
  }

  if (applied && await _removeJournal(prefs, gate)) {
    return UserBackupImportResult(
      ok: true,
      createdAt: validated.createdAt,
      importedKeys: List.unmodifiable(validated.entries.keys),
    );
  }

  // فشل تطبيق، أو نجح التطبيق وفشل حذف الجورنال (بقاؤه يعني أن
  // الإقلاع القادم سيرجع بالبيانات، فالصدق أن نرجع الآن ونقول).
  // في الحالتين: استرجاع فوري كامل، والجورنال لا يُحذف إلا بعده.
  final restored = await _restore(prefs, snapshot, gate);
  if (restored && await _removeJournal(prefs, gate)) {
    return const UserBackupImportResult(
      ok: false,
      error: 'فشلت كتابة أثناء الاستيراد، فرجعت بياناتك كاملة '
          'لما كانت عليه قبل الاستيراد. حاول مرة أخرى.',
    );
  }
  return const UserBackupImportResult(
    ok: false,
    error: 'فشلت كتابة أثناء الاستيراد ولم يكتمل الرجوع الفوري. '
        'لقطة الأمان محفوظة، وسيُسترجَع ما كان عند فتح التطبيق '
        'من جديد؛ أغلق رفيق وافتحه قبل أي تعديل.',
  );
}

/// تُستدعى عند الإقلاع قبل قراءة بيانات المستخدم: جورنال حاضر
/// يعني استيراداً لم يكتمل، فتُسترجَع لقطته كاملة (بما فيها حذف
/// مفاتيح كانت غائبة قبلاً) ثم يُحذف الجورنال. بلا جورنال لا
/// كتابة أصلاً. جورنال تالف أو استرجاع فاشل: يبقى الجورنال مكانه
/// ولا يُحذف، والنتيجة تقول ذلك بدل ادعاء سلامة.
Future<UserBackupRecoveryResult> recoverPendingImport(
  SharedPreferences prefs,
) =>
    _recover(prefs, _directGate);

Future<UserBackupRecoveryResult> _recover(
  SharedPreferences prefs,
  _WriteGate gate,
) async {
  if (!prefs.containsKey(userBackupJournalKey)) {
    return const UserBackupRecoveryResult(ok: true, recovered: false);
  }
  final snapshot = _decodeJournal(prefs.get(userBackupJournalKey));
  if (snapshot == null) {
    return const UserBackupRecoveryResult(
      ok: false,
      recovered: false,
      error: 'لقطة أمان استيراد سابق غير قابلة للقراءة، فبقيت '
          'مكانها ولم يُحذف شيء. البيانات الحالية كما هي على الجهاز.',
    );
  }
  if (!await _restore(prefs, snapshot, gate)) {
    return const UserBackupRecoveryResult(
      ok: false,
      recovered: false,
      error: 'لم يكتمل استرجاع ما قبل استيراد سابق؛ لقطة الأمان '
          'باقية وستُعاد المحاولة عند الفتح القادم.',
    );
  }
  if (!await _removeJournal(prefs, gate)) {
    // البيانات رجعت فعلاً؛ بقاء الجورنال يعني استرجاع اللقطة
    // نفسها عند الفتح القادم (عملية لا تغيّر شيئاً)، لا فقداً.
    return const UserBackupRecoveryResult(
      ok: false,
      recovered: true,
      error: 'رجعت البيانات لما قبل الاستيراد، لكن لقطة الأمان '
          'لم تُحذف بعد وستُحاوَل إزالتها عند الفتح القادم.',
    );
  }
  return const UserBackupRecoveryResult(ok: true, recovered: true);
}

// ------------------------------------------------------------------
// بصمة التلف: CRC-32 (IEEE) بـDart خالص
// ------------------------------------------------------------------

Map<String, Object?> _sortedByKey(Map<String, Object?> entries) {
  final keys = entries.keys.toList()..sort();
  return {for (final key in keys) key: entries[key]};
}

String _checksum({
  required String app,
  required int backupVersion,
  required String createdAtIso,
  required Map<String, Object?> entries,
}) {
  final canonical = jsonEncode({
    'app': app,
    'backupVersion': backupVersion,
    'createdAtIso': createdAtIso,
    'entries': _sortedByKey(entries),
  });
  final crc = _crc32(utf8.encode(canonical));
  return 'crc32:${crc.toRadixString(16).padLeft(8, '0')}';
}

final List<int> _crcTable = List.generate(256, (n) {
  var c = n;
  for (var k = 0; k < 8; k++) {
    c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
  }
  return c;
});

int _crc32(List<int> bytes) {
  var crc = 0xFFFFFFFF;
  for (final byte in bytes) {
    crc = _crcTable[(crc ^ byte) & 0xFF] ^ (crc >> 8);
  }
  return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}

// ------------------------------------------------------------------
// خطافات اختبار فقط
// ------------------------------------------------------------------

/// بصمة نسخة مصطنعة في الاختبارات (مفتاح غريب ببصمة سليمة مثلاً،
/// حتى يثبت أن القائمة البيضاء ترفضه لا البصمة).
@visibleForTesting
String userBackupChecksumForTesting({
  required String createdAtIso,
  required Map<String, Object?> entries,
  String app = userBackupAppId,
  int backupVersion = userBackupVersion,
}) =>
    _checksum(
      app: app,
      backupVersion: backupVersion,
      createdAtIso: createdAtIso,
      entries: entries,
    );

/// نص جورنال يلقط حالة [prefs] الحالية، لمحاكاة قتل منتصف استيراد.
@visibleForTesting
String importJournalTextForTesting(SharedPreferences prefs) =>
    _encodeJournal(_snapshot(prefs)!);

/// استيراد ببوابة كتابة تستطيع إفشال كتابة بعينها، لإثبات
/// الاسترجاع الفوري عند فشل كتابة أثناء التطبيق.
@visibleForTesting
Future<UserBackupImportResult> importUserBackupWithWriteGateForTesting(
  SharedPreferences prefs,
  String text,
  Future<bool> Function(String key, Future<bool> Function() perform) gate,
) =>
    _import(prefs, text, gate);
