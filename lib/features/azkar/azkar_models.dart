/// نماذج الأذكار ومنطق جلسة العدّ (المرحلة الرابعة).
/// منطق الجلسة Dart خالص بلا واجهة حتى يُختبر بسهولة.

import '../../core/utils/tolerant_json.dart';

/// ذكر واحد: نص كامل، عدد تكرار، مصدر ودرجة.
class DhikrItem {
  const DhikrItem({
    required this.id,
    required this.text,
    required this.repeat,
    required this.source,
    this.virtue,
  });

  /// معرّف ثابت لا يتغير (للمفضلة والقائمة المخصصة والتقدم).
  final String id;
  final String text;
  final int repeat;

  /// الدرجة والمصدر والرقم، مثل: «صحيح — البخاري 6306».
  final String source;

  /// فضل أو شرح مختصر موثّق فقط؛ يُحذف إن لم يثبت.
  final String? virtue;
}

/// قسم أذكار (صباح، مساء، نوم...).
class AzkarCategory {
  const AzkarCategory({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.iconName,
    required this.items,
  });

  final String id;
  final String title;
  final String subtitle;

  /// اسم أيقونة يحوّله ملف الواجهة إلى IconData (البيانات بلا Flutter).
  final String iconName;
  final List<DhikrItem> items;

  int get totalRepeats => items.fold(0, (sum, item) => sum + item.repeat);
}

/// سجل إكمال قسم في تاريخ معيّن.
class CompletionRecord {
  const CompletionRecord({
    required this.categoryId,
    required this.categoryTitle,
    required this.completedAt,
  });

  final String categoryId;
  final String categoryTitle;
  final DateTime completedAt;

  Map<String, dynamic> toJson() => {
        'categoryId': categoryId,
        'categoryTitle': categoryTitle,
        'completedAt': completedAt.toIso8601String(),
      };

  /// سجل محفوظ (E11): قسم بلا معرّف نصي أو تاريخ لا يُقرأ يُسقط
  /// هذا السجل وحده (null). خصوصاً لا `DateTime.now()` بديلاً عن
  /// تاريخ تالف: ذلك كان يخترع إكمالاً «اليوم» لم يحدث. عنوان
  /// تالف يرجع فارغاً، والسليم يمر كما هو بتاتاً.
  static CompletionRecord? tryFromJson(Object? value) {
    final json = jsonMap(value);
    if (json == null) return null;
    final categoryId = jsonString(json['categoryId']);
    final completedAt =
        DateTime.tryParse(jsonString(json['completedAt']) ?? '');
    if (categoryId == null || categoryId.isEmpty || completedAt == null) {
      return null;
    }
    return CompletionRecord(
      categoryId: categoryId,
      categoryTitle: jsonString(json['categoryTitle']) ?? '',
      completedAt: completedAt,
    );
  }

  factory CompletionRecord.fromJson(Map<String, dynamic> json) =>
      tryFromJson(json) ??
      CompletionRecord(
        categoryId: '',
        categoryTitle: '',
        completedAt: DateTime.fromMillisecondsSinceEpoch(0),
      );
}

/// تقدم محفوظ داخل قسم: موضع الذكر الحالي وما تبقّى من عدّه،
/// ومن البناء ب (E14) الإكمال الفعلي لكل ذكر بمعرّفه.
class AzkarProgress {
  const AzkarProgress(
      {required this.index, required this.remaining, this.done});

  final int index;
  final int remaining;

  /// تكرارات أُكملت فعلاً لكل ذكر، بمفتاح معرّفه الثابت (لا موضعه،
  /// فإعادة ترتيب المفضلة/القائمة المخصصة لا تنسب عدّ ذكر لغيره).
  /// `null` تعني تقدماً قديماً قبل E14 بلا معلومات تخطٍّ: يُعامل ما
  /// قبل موضعه مكتملاً بقرار عرفات — لا نعاقب بيانات قائمة ولا نعيد
  /// كتابة تاريخه — والدقة الفعلية من الجلسات الجديدة. خريطة فارغة
  /// ليست قديمة: جلسة جديدة أُعيدت من أولها.
  final Map<String, int>? done;

  Map<String, dynamic> toJson() => {
        'index': index,
        'remaining': remaining,
        // حقل إضافي فقط، ويُحذف عند غيابه حتى يمر القديم كما هو بتاتاً
        // ولا يتغير مفتاح ولا صيغة قائمة.
        if (done != null) 'done': done,
      };

  /// تقدم قسم محفوظ (E11): غير الخريطة يُسقط قسمه وحده (null)،
  /// وموضع سالب/خاطئ النوع يرجع 0 ومتبقٍّ أقل من 1 يرجع 1. الحد
  /// الأعلى يظل عند بناء الجلسة كما كان (يعرف طول القسم وتكراره)،
  /// فلا سقف مخترع هنا يمس تقدماً سليماً. `done` تالفة النوع تُعامل
  /// كتقدم قديم (حفظ للمستخدم لا محو)، وعنصر تالف فيها يُسقط وحده.
  static AzkarProgress? tryFromJson(Object? value) {
    final json = jsonMap(value);
    if (json == null) return null;
    final remaining = jsonInt(json['remaining']);
    Map<String, int>? done;
    final rawDone = jsonMap(json['done']);
    if (rawDone != null) {
      done = {};
      for (final entry in rawDone.entries) {
        final count = jsonInt(entry.value);
        if (count != null && count > 0) done[entry.key] = count;
      }
    }
    return AzkarProgress(
      index: jsonNonNegativeInt(json['index']),
      remaining: remaining == null || remaining < 1 ? 1 : remaining,
      done: done,
    );
  }

  factory AzkarProgress.fromJson(Map<String, dynamic> json) =>
      tryFromJson(json) ?? const AzkarProgress(index: 0, remaining: 1);
}

/// إعدادات تذكير الصباح والمساء (التفعيل الفعلي مع إشعارات المرحلة 6).
class AzkarReminderSettings {
  const AzkarReminderSettings({
    this.morningEnabled = false,
    this.morningHour = 6,
    this.morningMinute = 0,
    this.eveningEnabled = false,
    this.eveningHour = 17,
    this.eveningMinute = 0,
  });

  final bool morningEnabled;
  final int morningHour;
  final int morningMinute;
  final bool eveningEnabled;
  final int eveningHour;
  final int eveningMinute;

  AzkarReminderSettings copyWith({
    bool? morningEnabled,
    int? morningHour,
    int? morningMinute,
    bool? eveningEnabled,
    int? eveningHour,
    int? eveningMinute,
  }) {
    return AzkarReminderSettings(
      morningEnabled: morningEnabled ?? this.morningEnabled,
      morningHour: morningHour ?? this.morningHour,
      morningMinute: morningMinute ?? this.morningMinute,
      eveningEnabled: eveningEnabled ?? this.eveningEnabled,
      eveningHour: eveningHour ?? this.eveningHour,
      eveningMinute: eveningMinute ?? this.eveningMinute,
    );
  }

  Map<String, dynamic> toJson() => {
        'morningEnabled': morningEnabled,
        'morningHour': morningHour,
        'morningMinute': morningMinute,
        'eveningEnabled': eveningEnabled,
        'eveningHour': eveningHour,
        'eveningMinute': eveningMinute,
      };

  /// متسامحة حقلاً حقلاً (E11): ساعة 99 أو دقيقة سالبة أو نوع
  /// خاطئ ترجع لافتراضي حقلها وحده دون قصّ مخترع (99 ليست 23)،
  /// وباقي الإعدادات — ومنها تفعيل الطرف الآخر — كما هي بتاتاً.
  factory AzkarReminderSettings.fromJson(Map<String, dynamic> json) {
    return AzkarReminderSettings(
      morningEnabled: jsonBool(json['morningEnabled'], false),
      morningHour: jsonIntInRange(json['morningHour'], 6, 0, 23),
      morningMinute: jsonIntInRange(json['morningMinute'], 0, 0, 59),
      eveningEnabled: jsonBool(json['eveningEnabled'], false),
      eveningHour: jsonIntInRange(json['eveningHour'], 17, 0, 23),
      eveningMinute: jsonIntInRange(json['eveningMinute'], 0, 0, 59),
    );
  }
}

/// نتيجة ضغطة عدّاد واحدة. [endedIncomplete]: وصلت الجلسة لنهاية
/// ما يمكن تقدمه لكن أذكاراً متخطاة لم تكتمل — لا إكمال ولا سجل (E14).
enum TapResult { counted, advanced, finished, endedIncomplete }

/// جلسة قراءة قائمة أذكار: عدّاد تنازلي وانتقال تلقائي للتالي،
/// بإكمال فعلي لكل ذكر (E14): التخطي لا يُحتسب في النسبة ولا يُسجل
/// إكمال قسم، والعدّ الجزئي قبل التخطي يبقى محفوظاً كما فعله المستخدم.
class AzkarSession {
  AzkarSession(this.items, {AzkarProgress? resume})
      : index = _clampIndex(items, resume?.index ?? 0),
        _done = _initialDone(items, resume) {
    assert(items.isNotEmpty, 'جلسة الأذكار تحتاج ذكراً واحداً على الأقل');
  }

  final List<DhikrItem> items;
  int index;

  /// تكرارات فعلية لكل موضع، مقصوصة على تكرار ذكرها.
  final List<int> _done;

  /// اكتمل القسم كله فعلاً في هذه الجلسة. لا تصبح true بمتخطيات أبداً.
  bool finished = false;

  static int _clampIndex(List<DhikrItem> items, int value) {
    if (items.isEmpty) return 0;
    return value.clamp(0, items.length - 1);
  }

  static List<int> _initialDone(List<DhikrItem> items, AzkarProgress? resume) {
    if (items.isEmpty) return [];
    final saved = resume?.done;
    if (saved != null) {
      // تقدم جديد: خريطة الإكمال الفعلي هي الحقيقة، لا الموضع.
      return [
        for (final item in items) (saved[item.id] ?? 0).clamp(0, item.repeat),
      ];
    }
    if (resume == null) return List.filled(items.length, 0);
    // تقدم قديم بلا معلومات تخطٍّ (قرار عرفات): ما قبل الموضع
    // المحفوظ مكتمل، والحالي بما يفيد متبقّيه، وما بعده لم يبدأ.
    final idx = _clampIndex(items, resume.index);
    final remaining = resume.remaining.clamp(1, items[idx].repeat);
    return [
      for (var i = 0; i < items.length; i++)
        i < idx
            ? items[i].repeat
            : i == idx
                ? items[i].repeat - remaining
                : 0,
    ];
  }

  DhikrItem get current => items[index];

  /// متبقّي الذكر الحالي فعلاً؛ صفر إن عاد المستخدم لذكر مكتمل.
  int get remaining => current.repeat - _done[index];

  bool get isFullyComplete =>
      items.asMap().entries.every((e) => _done[e.key] >= e.value.repeat);

  int get completedItems =>
      items.asMap().entries.where((e) => _done[e.key] >= e.value.repeat).length;

  /// أذكار قبل الموضع الحالي لم تكتمل (تُخطيت أو عُدّت جزئياً).
  int get skippedBeforeCurrent => [
        for (var i = 0; i < index; i++)
          if (_done[i] < items[i].repeat) i,
      ].length;

  /// نسبة إنجاز القسم من التكرارات الفعلية وحدها (0..1).
  double get progress {
    final total = items.fold<int>(0, (sum, item) => sum + item.repeat);
    if (total == 0) return 0;
    return _done.fold<int>(0, (a, b) => a + b) / total;
  }

  AzkarProgress get snapshot => AzkarProgress(
        index: index,
        // صفر متبقٍّ يُحفظ 1 توافقاً مع قارئ ما قبل E14؛ خريطة done
        // هي الحقيقة عند القراءة الجديدة.
        remaining: remaining < 1 ? 1 : remaining,
        done: {
          for (var i = 0; i < items.length; i++)
            if (_done[i] > 0) items[i].id: _done[i],
        },
      );

  int? _nextIncomplete({required int from}) {
    for (var i = from; i < items.length; i++) {
      if (_done[i] < items[i].repeat) return i;
    }
    return null;
  }

  /// ضغطة واحدة: تعدّ تكراراً فعلياً. عند إكمال الذكر تنتقل لأقرب
  /// ذكر لم يكتمل بعده؛ وإن اكتمل الكل تنهي، وإن بقي متخطًى خلفها
  /// تبلّغ [TapResult.endedIncomplete] بلا إكمال كاذب.
  TapResult tap() {
    if (finished) return TapResult.finished;
    if (remaining > 0) {
      _done[index]++;
      if (remaining > 0) return TapResult.counted;
    }
    // اكتمل الحالي بهذه الضغطة، أو كان مكتملاً وعاد إليه المستخدم.
    if (isFullyComplete) {
      finished = true;
      return TapResult.finished;
    }
    final next = _nextIncomplete(from: index + 1);
    if (next == null) return TapResult.endedIncomplete;
    index = next;
    return TapResult.advanced;
  }

  /// الانتقال لأول ذكر لم يكتمل (زر «إكمال المتبقي»). يرجع false إن
  /// لم يبقَ شيء.
  bool goToFirstIncomplete() {
    final first = _nextIncomplete(from: 0);
    if (first == null) return false;
    index = first;
    finished = false;
    return true;
  }

  /// إعادة عدّاد الذكر الحالي فقط؛ عدّه الفعلي يعود صفراً بصراحة.
  void resetCurrent() {
    _done[index] = 0;
    finished = false;
  }

  /// إعادة القسم من أوله، بلا أي إكمال منقول من الجولة السابقة.
  void restart() {
    index = 0;
    _done.fillRange(0, _done.length, 0);
    finished = false;
  }

  /// تخطّي للذكر التالي يدوياً: عدّ الحالي الجزئي يبقى كما هو،
  /// ولا يُحتسب ما لم يُعدّ.
  bool next() {
    if (index >= items.length - 1) return false;
    index++;
    finished = false;
    return true;
  }

  /// رجوع للذكر السابق بعدّه الفعلي المحفوظ، لا بعدّاد مصفّر.
  bool previous() {
    if (index <= 0) return false;
    index--;
    finished = false;
    return true;
  }
}
