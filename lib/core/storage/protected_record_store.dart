import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../utils/load_gate.dart';

/// تحقق نطاق بيانات سجل: يرجع true للبيانات الممكنة وحدها.
///
/// يُستدعى على البيانات بإصدار المخطط الحالي دائماً (بعد الترحيل عند
/// القراءة، وقبل أي كتابة عند الحفظ). إرجاع false أو رمي خطأ معناهما
/// واحد: البيانات مستحيلة/تالفة، فلا تُكتب ولا تُقدَّم للمستخدم.
/// يستلم نسخة، فتعديلها داخله لا يمس البيانات الحقيقية.
typedef ProtectedRecordValidator = bool Function(Map<String, dynamic> data);

/// ترحيل بيانات من إصدار مخطط أقدم إلى الإصدار الحالي مباشرة.
///
/// يستلم رقم الإصدار المحفوظ ونسخة من بياناته، ويرجع بيانات الإصدار
/// الحالي كاملة. خطوات الترحيل المتتابعة (1←2←3) شأن صاحب السجل داخل
/// هذه الدالة الواحدة. الرمي يعني أن النسخة غير قابلة للاستخدام،
/// فيُجرَّب ما عداها بدل تقديم بيانات نصف مرحّلة.
typedef ProtectedRecordMigrator = Map<String, dynamic> Function(
  int fromSchemaVersion,
  Map<String, dynamic> data,
);

/// نوع فشل تحميل صريح: لا افتراضي يحل محله ولا كتابة فوقه في الحالين.
enum ProtectedRecordFailureKind {
  /// بيانات حاضرة لكن لا خانة صالحة منها (JSON/checksum/نطاق/ترحيل).
  corruptData,

  /// خانة سليمة الـchecksum بإصدار مخطط أحدث مما يعرفه هذا البناء:
  /// كتبها تطبيق أحدث، فلا نقرأها بتخمين ولا ندهسها بقديم.
  newerSchema,
}

/// فشل تحميل سجل محمي. يُرمى من [ProtectedRecordStore.load]، وتبقى
/// الكتابات مرفوضة طول الجلسة كما في روح [LoadGate]: حالة فارغة أو
/// افتراضية لا تحل أبداً محل بيانات لم نستطع قراءتها.
class ProtectedRecordLoadException implements Exception {
  const ProtectedRecordLoadException(this.kind, this.message);

  final ProtectedRecordFailureKind kind;
  final String message;

  @override
  String toString() => 'ProtectedRecordLoadException($kind): $message';
}

/// فشل كتابة قبل التزامها (خانة لم تُقبل أو لم تثبت عند إعادة قراءتها،
/// أو مؤشر لم يُقلب). السجل الملتزم السابق يبقى هو الساري كما كان.
class ProtectedRecordWriteException implements Exception {
  const ProtectedRecordWriteException(this.message);

  final String message;

  @override
  String toString() => 'ProtectedRecordWriteException: $message';
}

/// سجل مقروء أو محفوظ للتو، ببياناته بإصدار المخطط الحالي دائماً.
class ProtectedRecord {
  ProtectedRecord._({
    required Map<String, dynamic> data,
    required this.schemaVersion,
    required this.generation,
    required this.savedAt,
    required this.recovered,
    required this.migratedFromVersion,
  }) : _data = data;

  final Map<String, dynamic> _data;

  /// نسخة JSON عميقة جديدة كل مرة، فتعديل ما يستلمه المستدعي لا
  /// يفسد حالة المخزن في الذاكرة. السجلات هنا صغيرة، والنسخ أرخص
  /// من مطاردة تعديل صامت.
  Map<String, dynamic> get data => _jsonCopy(_data);

  /// إصدار المخطط الذي تُقرأ به [data] الآن (الحالي، بعد أي ترحيل).
  final int schemaVersion;

  /// رقم الكتابة الملتزمة: يبدأ 1 ويزيد واحداً مع كل حفظ ناجح.
  final int generation;

  /// وقت الحفظ UTC كما كُتب في المظروف.
  final DateTime savedAt;

  /// true إن جاءت البيانات من خانة الاحتياط أو بلا مؤشر سليم
  /// (مؤشر تالف/غائب أو خانة نشطة تالفة) لا من المسار الطبيعي.
  /// للتشخيص وإخبار المستخدم إن لزم، لا لتغيير المعنى.
  final bool recovered;

  /// إصدار المخطط المحفوظ إن رُحّلت البيانات عند التحميل، وإلا null.
  /// الترحيل في الذاكرة فقط: التحميل لا يكتب أبداً، وأول حفظ تالٍ
  /// هو ما يثبّت الإصدار الحالي على القرص.
  final int? migratedFromVersion;
}

/// مخزن سجل جديد واحد محمي في shared_preferences: خانتا A/B ومؤشر
/// التزام واحد، لسجلات مستقبلية (ختمة رمضان مثلاً) لا لترحيل مفاتيح
/// قائمة — [recordKey] يجب أن يكون مفتاحاً جديداً لم يُستعمل قط،
/// ويثبت بعد أول إصدار يصل الهاتف كأي مفتاح تخزين في المشروع.
///
/// المظروف في كل خانة نص JSON واحد:
/// `{schemaVersion, generation, savedAtIso, checksum, data}`،
/// والـchecksum هو CRC-32 (IEEE) بـDart خالص على UTF-8 للمظروف
/// بلا حقل الـchecksum نفسه، بترتيب حقول ثابت. **كشف تلف عرضي
/// (كتابة مقطوعة، بتّات مقلوبة) لا أمن**: من يعدّل الملف قصداً
/// يستطيع حساب checksum جديد، ولا ادّعاء غير ذلك.
///
/// قواعد صريحة ولا استثناء فيها:
/// 1. الحفظ يكتب الخانة غير النشطة كاملة، ثم يعيد قراءتها ويثبت
///    نصها وchecksumها ونطاقها، وعندها فقط يقلب المؤشر إليها.
///    قتل العملية في أي لحظة قبل القلب يُبقي الملتزم السابق سارياً،
///    وخانة كاملة لم يُقلب إليها المؤشر كتابة غير ملتزمة تُتجاهل
///    ما دام المؤشر سليماً وخانته صالحة، مهما علا رقم جيلها.
/// 2. التحميل لا يكتب أبداً (لا إصلاح مؤشر ولا تثبيت ترحيل). مؤشر
///    تالف/غائب: أحدث خانة صالحة جيلاً. خانة نشطة تالفة (نوع، JSON،
///    مظروف ناقص، checksum، نطاق مستحيل عبر validate، ترحيل فاشل):
///    الخانة الأخرى إن صلحت. بيانات حاضرة ولا خانة صالحة: فشل
///    تحميل صريح، لا افتراضي ولا كتابة فوقها — ولا حذف مؤكَّد حتى،
///    فالتجميد حتى مرحلة نسخ/استرجاع تعرف ما تفعل، كقاعدة [LoadGate].
/// 3. خانة سليمة الـchecksum بإصدار أحدث من المدعوم — نشطة كانت أو
///    احتياطاً — توقف التحميل والكتابات معاً: بيانات تطبيق أحدث لا
///    تُقرأ بتخمين، والرجوع لخانة قديمة ثم الكتابة فوق الجديدة
///    فقدان صامت. الإصدار الأقدم عبر migrate وحدها؛ بلا migrate
///    أو بترحيل يرمي فالخانة غير قابلة للاستخدام لا بيانات نصف حية.
/// 4. لا كتابة قبل تحميل ناجح مكتمل: الحفظ قبل أن يعود [load] بنجاح
///    مرفوض لا مؤجَّل، لأن بياناته حُسبت حتماً قبل رؤية المحفوظ.
///    أول تشغيل (لا خانات) تحميل ناجح بـnull. مؤشر وحيد بلا خانات
///    لا بيانات يدهسها الحفظ، فيُعامل كفارغ.
/// 5. الكتابات مسلسلة في طابور واحد بترتيب استدعائها، فلا سباق
///    خانات ولا مؤشر بين حفظات متزامنة، وفشل واحدة لا يقتل الطابور.
///    الطابور داخل هذه النسخة وهذه العملية فقط: نسخة مخزن واحدة
///    لكل [recordKey] في التطبيق شرط لا رفاهية.
/// 6. الحذف فقط بـ`clear(confirmed: true)` صريحة من فعل مستخدم
///    مؤكَّد، وإلا رفض. لا حذف ضمني في أي مسار آخر.
///
/// حدود معلَنة: إعادة قراءة الخانة تثبت القيمة التي قبلها
/// shared_preferences (ذاكرته المؤقتة على الأقل)، لا fsync على
/// القرص — انقطاع طاقة في اللحظة الخاطئة شأن نظام الملفات، وحمايتنا
/// أن خانة مقطوعة يكشفها الـchecksum فيسري الملتزم السابق. ومؤشر
/// ضائع مع خانة كاملة غير ملتزمة لا يُميَّز عن مؤشر تالف، فتُسترد
/// أحدث خانة صالحة: حفظ البيانات مقدَّم على نقاء الالتزام هنا.
/// والحذف ثلاث إزالات لا عملية واحدة؛ قتل منتصفه قد يُبقي خانة
/// تُسترد عند التحميل التالي، وفشل إزالة معلَن يجمّد كتابات الجلسة.
class ProtectedRecordStore {
  ProtectedRecordStore({
    required this.recordKey,
    this.currentSchemaVersion = 1,
    ProtectedRecordValidator? validate,
    ProtectedRecordMigrator? migrate,
    PrefsLoader? prefsLoader,
    DateTime Function()? clock,
  })  : _validate = validate,
        _migrate = migrate,
        _prefsLoader = prefsLoader ?? defaultPrefsLoader,
        _clock = clock ?? DateTime.now {
    if (recordKey.trim().isEmpty) {
      throw ArgumentError.value(recordKey, 'recordKey', 'مفتاح فارغ');
    }
    if (currentSchemaVersion < 1) {
      throw ArgumentError.value(
        currentSchemaVersion,
        'currentSchemaVersion',
        'إصدار المخطط يبدأ من 1',
      );
    }
    // يبدأ التحميل مرة واحدة من البناء، والبوابة تبتلع الخطأ إلى
    // false حتى لا يصير غير معالَج؛ سببه محفوظ في _loadError ليرميه
    // load() صريحاً لمن ينتظره.
    _gate = LoadGate(_performLoad);
  }

  /// جذر مفاتيح السجل الجديد الثابت، مثل `khatma_record`.
  final String recordKey;

  /// إصدار المخطط الذي يكتبه هذا البناء ويقرأ بياناته به.
  final int currentSchemaVersion;

  final ProtectedRecordValidator? _validate;
  final ProtectedRecordMigrator? _migrate;
  final PrefsLoader _prefsLoader;
  final DateTime Function() _clock;

  late final LoadGate _gate;
  SharedPreferences? _prefs;
  ProtectedRecord? _current;
  _Slot? _activeSlot;
  Object? _loadError;
  String? _frozenReason;
  Future<void> _queue = Future.value();

  /// مفاتيح التخزين الثلاثة، للتشخيص ومرحلة النسخ لاحقاً. لا يكتب
  /// إليها غير هذا المخزن.
  String get slotAKey => '$recordKey.slot_a';
  String get slotBKey => '$recordKey.slot_b';
  String get pointerKey => '$recordKey.pointer';

  /// هل اكتمل تحميل ناجح؟ قبلها [current] بـnull لا يعني فارغاً.
  bool get loadSucceeded => _gate.succeeded;

  /// السجل الساري في الذاكرة الآن (بعد التحميل والحفظات)، أو null
  /// لفارغٍ ثبت فراغه. لا يعيد قراءة القرص أبداً.
  ProtectedRecord? get current => _current;

  /// التحميل الأول الوحيد: null لأول تشغيل، والسجل الساري إن وجد،
  /// ورمي [ProtectedRecordLoadException] (أو خطأ القراءة الأصلي)
  /// عند فشل صريح. الاستدعاءات التالية ترجع الحالة في الذاكرة كما
  /// حدّثتها الحفظات، لا قراءة قرص جديدة.
  Future<ProtectedRecord?> load() async {
    if (!await _gate.ready) {
      throw _loadError ?? StateError('فشل تحميل السجل $recordKey');
    }
    return _current;
  }

  /// حفظ بيانات كاملة جديدة بإصدار المخطط الحالي، في الطابور
  /// بترتيب الاستدعاء. تُؤخذ نسخة JSON من [data] لحظة الاستدعاء،
  /// فتعديل المستدعي خريطته بعدها لا يتسرب. مرفوض بـ[StateError]
  /// قبل تحميل ناجح أو بعد تجميد، وبـ[ArgumentError] لبيانات ليست
  /// JSON أو رفضها تحقق النطاق — في الحالين بلا مساس بالمحفوظ.
  Future<ProtectedRecord> save(Map<String, dynamic> data) {
    final block = _writeBlock();
    if (block != null) return Future.error(block);
    final Map<String, dynamic> snapshot;
    try {
      snapshot = _jsonCopy(data);
    } catch (_) {
      return Future.error(
        ArgumentError('بيانات $recordKey ليست JSON قابلة للحفظ'),
      );
    }
    if (!_isValid(snapshot)) {
      return Future.error(
        ArgumentError('بيانات $recordKey رفضها تحقق النطاق، فلن تُكتب'),
      );
    }
    return _enqueue(() => _saveNow(snapshot));
  }

  /// تصفير السجل كله (الخانتان والمؤشر) بفعل مستخدم مؤكَّد فقط:
  /// [confirmed] غير true رفض صريح، وبعد تحميل فاشل لا حذف أصلاً
  /// (القاعدة 2). يدخل الطابور نفسه فلا يسبق حفظاً قبله ولا يلحقه
  /// حفظ محسوب من حالة ما قبل الحذف دون ترتيب معلَن.
  Future<void> clear({required bool confirmed}) {
    if (!confirmed) {
      return Future.error(
        ArgumentError('حذف $recordKey بلا تأكيد صريح مرفوض'),
      );
    }
    final block = _writeBlock();
    if (block != null) return Future.error(block);
    return _enqueue(_clearNow);
  }

  StateError? _writeBlock() {
    if (_frozenReason != null) return StateError(_frozenReason!);
    if (_gate.succeeded) return null;
    if (_loadError != null) {
      return StateError(
        'لا كتابة على $recordKey بعد فشل تحميله: $_loadError',
      );
    }
    return StateError('لا كتابة على $recordKey قبل اكتمال تحميل ناجح');
  }

  Future<T> _enqueue<T>(Future<T> Function() operation) {
    final result = _queue.then((_) => operation());
    // الطابور نفسه لا يموت بخطأ عملية: الخطأ يصل صاحبها في result،
    // وما بعدها يجري على حالة معروفة (حفظ فاشل قبل القلب لا يغيّر
    // الساري، وحذف فاشل يجمّد فيرفض ما بعده بنفسه).
    _queue = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<void> _performLoad() async {
    try {
      final prefs = await _prefsLoader();
      _prefs = prefs;
      final reads = {
        for (final slot in _Slot.values) slot: _readSlot(prefs, slot),
      };

      // إصدار أحدث سليم الـchecksum في أي خانة يوقف كل شيء قبل أي
      // اختيار (القاعدة 3). الأحدث التالف الـchecksum لا يُصدَّق
      // إصداره أصلاً، فهو خانة غير قابلة للاستخدام كغيرها.
      final newer =
          reads.values.where((r) => r.status == _SlotStatus.newer).toList();
      if (newer.isNotEmpty) {
        throw ProtectedRecordLoadException(
          ProtectedRecordFailureKind.newerSchema,
          'السجل $recordKey بإصدار مخطط '
          '${newer.first.schemaVersion} والمدعوم $currentSchemaVersion؛ '
          'بيانات تطبيق أحدث لا تُقرأ ولا تُدهس',
        );
      }

      final rawPointer = prefs.get(pointerKey);
      final pointed = switch (rawPointer) {
        'a' => _Slot.a,
        'b' => _Slot.b,
        _ => null,
      };

      _SlotRead? chosen;
      var recovered = false;
      if (pointed != null) {
        final active = reads[pointed]!;
        final other = reads[pointed.other]!;
        if (active.status == _SlotStatus.valid) {
          // المؤشر سليم وخانته صالحة: هي السارية وحدها، ولو حملت
          // الأخرى جيلاً أعلى — كتابة لم تلتزم (القاعدة 1).
          chosen = active;
        } else if (other.status == _SlotStatus.valid) {
          chosen = other;
          recovered = true;
        }
      } else {
        // مؤشر تالف أو غائب: أحدث خانة صالحة جيلاً، وتساوي الجيل
        // (لا يصنعه هذا المخزن) يُحسم بـA حسماً ثابتاً لا عشوائياً.
        final valid =
            reads.values.where((r) => r.status == _SlotStatus.valid).toList()
              ..sort((x, y) {
                final byGeneration =
                    y.parsed!.generation.compareTo(x.parsed!.generation);
                return byGeneration != 0
                    ? byGeneration
                    : x.slot.index.compareTo(y.slot.index);
              });
        if (valid.isNotEmpty) {
          chosen = valid.first;
          recovered = true;
        }
      }

      if (chosen == null) {
        final unusable = reads.values
            .where((r) => r.status == _SlotStatus.unusable)
            .toList();
        if (unusable.isNotEmpty) {
          throw ProtectedRecordLoadException(
            ProtectedRecordFailureKind.corruptData,
            'السجل $recordKey حاضر ولا خانة صالحة منه '
            '(${unusable.map((r) => '${r.slot.name}: ${r.reason}').join('؛ ')})؛ '
            'لا افتراضي ولا كتابة فوقه',
          );
        }
        // لا خانات: أول تشغيل، أو مؤشر وحيد لا بيانات خلفه.
        return;
      }

      _activeSlot = chosen.slot;
      _current = _recordOf(chosen.parsed!, recovered: recovered);
    } catch (error) {
      _loadError = error;
      rethrow;
    }
  }

  Future<ProtectedRecord> _saveNow(Map<String, dynamic> snapshot) async {
    final block = _writeBlock();
    if (block != null) throw block;
    final prefs = _prefs!;
    final target = _activeSlot?.other ?? _Slot.a;
    final generation = (_current?.generation ?? 0) + 1;
    final savedAt = _clock().toUtc();
    final savedAtIso = savedAt.toIso8601String();
    final encoded = jsonEncode({
      'schemaVersion': currentSchemaVersion,
      'generation': generation,
      'savedAtIso': savedAtIso,
      'checksum': _checksumFor(
        schemaVersion: currentSchemaVersion,
        generation: generation,
        savedAtIso: savedAtIso,
        data: snapshot,
      ),
      'data': snapshot,
    });

    // الخانة غير النشطة كاملة أولاً، والملتزم السابق لا يُلمس.
    if (!await prefs.setString(_keyFor(target), encoded)) {
      throw ProtectedRecordWriteException(
        'لم تُقبل كتابة خانة ${target.name} للسجل $recordKey',
      );
    }
    // إثبات ما قُبل فعلاً: النص نفسه حرفياً، ثم فكّه وchecksumه
    // ونطاقه كأي قراءة — لا قلب مؤشر إلى خانة لم تثبت.
    final readBack = _readSlot(prefs, target);
    if (prefs.get(_keyFor(target)) != encoded ||
        readBack.status != _SlotStatus.valid ||
        readBack.parsed!.generation != generation) {
      throw ProtectedRecordWriteException(
        'خانة ${target.name} للسجل $recordKey لم تثبت عند إعادة '
        'قراءتها، فلم يُقلب المؤشر وبقي السابق سارياً',
      );
    }
    if (!await prefs.setString(pointerKey, target.name)) {
      throw ProtectedRecordWriteException(
        'لم يُقلب مؤشر $recordKey إلى ${target.name}، '
        'فبقي الملتزم السابق سارياً',
      );
    }

    _activeSlot = target;
    return _current = ProtectedRecord._(
      data: snapshot,
      schemaVersion: currentSchemaVersion,
      generation: generation,
      savedAt: savedAt,
      recovered: false,
      migratedFromVersion: null,
    );
  }

  Future<void> _clearNow() async {
    final block = _writeBlock();
    if (block != null) throw block;
    final prefs = _prefs!;
    try {
      // الخانات ثم المؤشر: مؤشر وحيد متبقٍّ يُقرأ فارغاً، أما خانة
      // متبقية بلا مؤشر فتُسترد — ترتيب يجعل القتل منتصف الحذف
      // أقرب إلى ما أكّده المستخدم.
      for (final key in [slotAKey, slotBKey, pointerKey]) {
        if (!await prefs.remove(key)) {
          throw ProtectedRecordWriteException('لم يُزل $key');
        }
      }
      if ([slotAKey, slotBKey, pointerKey].any((k) => prefs.get(k) != null)) {
        throw ProtectedRecordWriteException(
          'بقي من السجل $recordKey شيء بعد الحذف',
        );
      }
    } catch (_) {
      // حذف نصف منجز حالة لا نعرف ساريها بيقين: تجميد الجلسة،
      // والتحميل التالي يقرأ ما على القرص فعلاً ويقرر بقواعده.
      _frozenReason =
          'حذف $recordKey لم يكتمل بيقين، فكتابات هذه الجلسة مجمّدة';
      rethrow;
    }
    _activeSlot = null;
    _current = null;
  }

  String _keyFor(_Slot slot) => slot == _Slot.a ? slotAKey : slotBKey;

  ProtectedRecord _recordOf(_ParsedEnvelope parsed,
          {required bool recovered}) =>
      ProtectedRecord._(
        data: parsed.data,
        schemaVersion: currentSchemaVersion,
        generation: parsed.generation,
        savedAt: parsed.savedAt,
        recovered: recovered,
        migratedFromVersion: parsed.migratedFromVersion,
      );

  bool _isValid(Map<String, dynamic> data) {
    final validate = _validate;
    if (validate == null) return true;
    try {
      return validate(_jsonCopy(data));
    } catch (_) {
      return false;
    }
  }

  /// تصنيف خانة واحدة دون رمي: غائبة، صالحة (بعد ترحيل ونطاق)،
  /// أحدث سليمة الـchecksum، أو غير قابلة للاستخدام بسبب معلَن.
  /// حقول مظروف زائدة لا نعرفها تُتجاهل، فالـchecksum على الحقول
  /// الأربعة المعروفة وحدها.
  _SlotRead _readSlot(SharedPreferences prefs, _Slot slot) {
    final raw = prefs.get(_keyFor(slot));
    if (raw == null) return _SlotRead(slot, _SlotStatus.absent);
    if (raw is! String) {
      return _SlotRead(slot, _SlotStatus.unusable, reason: 'ليست نصاً');
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return _SlotRead(slot, _SlotStatus.unusable, reason: 'JSON تالف');
    }
    if (decoded is! Map<String, dynamic>) {
      return _SlotRead(slot, _SlotStatus.unusable, reason: 'لا مظروف');
    }
    final schemaVersion = decoded['schemaVersion'];
    final generation = decoded['generation'];
    final savedAtIso = decoded['savedAtIso'];
    final checksum = decoded['checksum'];
    final data = decoded['data'];
    if (schemaVersion is! int ||
        schemaVersion < 1 ||
        generation is! int ||
        generation < 1 ||
        savedAtIso is! String ||
        checksum is! String ||
        data is! Map<String, dynamic>) {
      return _SlotRead(
        slot,
        _SlotStatus.unusable,
        reason: 'مظروف ناقص أو بأنواع خاطئة',
      );
    }
    final savedAt = DateTime.tryParse(savedAtIso);
    if (savedAt == null) {
      return _SlotRead(slot, _SlotStatus.unusable, reason: 'وقت حفظ تالف');
    }
    // الـchecksum قبل تصديق أي حقل، الإصدار نفسه ضمناً.
    if (checksum.toLowerCase() !=
        _checksumFor(
          schemaVersion: schemaVersion,
          generation: generation,
          savedAtIso: savedAtIso,
          data: data,
        )) {
      return _SlotRead(
        slot,
        _SlotStatus.unusable,
        reason: 'checksum لا يطابق',
      );
    }
    if (schemaVersion > currentSchemaVersion) {
      return _SlotRead(
        slot,
        _SlotStatus.newer,
        schemaVersion: schemaVersion,
      );
    }

    var effective = data;
    int? migratedFromVersion;
    if (schemaVersion < currentSchemaVersion) {
      final migrate = _migrate;
      if (migrate == null) {
        return _SlotRead(
          slot,
          _SlotStatus.unusable,
          reason: 'إصدار $schemaVersion أقدم وبلا migrate',
        );
      }
      try {
        effective = _jsonCopy(migrate(schemaVersion, _jsonCopy(data)));
      } catch (_) {
        return _SlotRead(slot, _SlotStatus.unusable, reason: 'ترحيل فاشل');
      }
      migratedFromVersion = schemaVersion;
    }
    if (!_isValid(effective)) {
      return _SlotRead(
        slot,
        _SlotStatus.unusable,
        reason: 'رفضها تحقق النطاق',
      );
    }
    return _SlotRead(
      slot,
      _SlotStatus.valid,
      parsed: _ParsedEnvelope(
        data: effective,
        generation: generation,
        savedAt: savedAt.toUtc(),
        migratedFromVersion: migratedFromVersion,
      ),
    );
  }
}

enum _Slot {
  a,
  b;

  _Slot get other => this == _Slot.a ? _Slot.b : _Slot.a;
}

enum _SlotStatus { absent, valid, unusable, newer }

class _SlotRead {
  const _SlotRead(
    this.slot,
    this.status, {
    this.parsed,
    this.reason,
    this.schemaVersion,
  });

  final _Slot slot;
  final _SlotStatus status;
  final _ParsedEnvelope? parsed;
  final String? reason;

  /// إصدار الخانة الأحدث، لرسالة فشل تقول الرقم لا تخمّنه.
  final int? schemaVersion;
}

class _ParsedEnvelope {
  const _ParsedEnvelope({
    required this.data,
    required this.generation,
    required this.savedAt,
    required this.migratedFromVersion,
  });

  final Map<String, dynamic> data;
  final int generation;
  final DateTime savedAt;
  final int? migratedFromVersion;
}

Map<String, dynamic> _jsonCopy(Map<String, dynamic> data) =>
    jsonDecode(jsonEncode(data)) as Map<String, dynamic>;

/// CRC-32 على المظروف بلا حقل الـchecksum، بترتيب حقول ثابت هنا
/// وحدها. ترتيب مفاتيح [data] كما كُتبت: فكّ JSON يحفظ ترتيب الوثيقة،
/// فإعادة الترميز عند القراءة تطابق ما حُسب عند الكتابة.
String _checksumFor({
  required int schemaVersion,
  required int generation,
  required String savedAtIso,
  required Map<String, dynamic> data,
}) {
  final payload = jsonEncode({
    'schemaVersion': schemaVersion,
    'generation': generation,
    'savedAtIso': savedAtIso,
    'data': data,
  });
  return _crc32(utf8.encode(payload)).toRadixString(16).padLeft(8, '0');
}

/// CRC-32 (IEEE 802.3، متعدد الحدود المنعكس 0xEDB88320) بتّاً بتّاً
/// بلا جدول: سجلات صغيرة، والوضوح مقدَّم على سرعة لا نحتاجها.
/// كشف تلف عرضي لا أمن، كما هو معلَن في [ProtectedRecordStore].
int _crc32(List<int> bytes) {
  var crc = 0xFFFFFFFF;
  for (final byte in bytes) {
    crc ^= byte;
    for (var bit = 0; bit < 8; bit++) {
      crc = crc & 1 != 0 ? (crc >> 1) ^ 0xEDB88320 : crc >> 1;
    }
  }
  return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}
