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

/// تقدم محفوظ داخل قسم: موضع الذكر الحالي وما تبقّى من عدّه.
class AzkarProgress {
  const AzkarProgress({required this.index, required this.remaining});

  final int index;
  final int remaining;

  Map<String, dynamic> toJson() => {'index': index, 'remaining': remaining};

  /// تقدم قسم محفوظ (E11): غير الخريطة يُسقط قسمه وحده (null)،
  /// وموضع سالب/خاطئ النوع يرجع 0 ومتبقٍّ أقل من 1 يرجع 1. الحد
  /// الأعلى يظل عند بناء الجلسة كما كان (يعرف طول القسم وتكراره)،
  /// فلا سقف مخترع هنا يمس تقدماً سليماً.
  static AzkarProgress? tryFromJson(Object? value) {
    final json = jsonMap(value);
    if (json == null) return null;
    final remaining = jsonInt(json['remaining']);
    return AzkarProgress(
      index: jsonNonNegativeInt(json['index']),
      remaining: remaining == null || remaining < 1 ? 1 : remaining,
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

/// نتيجة ضغطة عدّاد واحدة.
enum TapResult { counted, advanced, finished }

/// جلسة قراءة قائمة أذكار: عدّاد تنازلي وانتقال تلقائي للتالي.
class AzkarSession {
  AzkarSession(this.items, {AzkarProgress? resume})
      : index = _clampIndex(items, resume?.index ?? 0),
        remaining = _clampRemaining(items, resume) {
    assert(items.isNotEmpty, 'جلسة الأذكار تحتاج ذكراً واحداً على الأقل');
  }

  final List<DhikrItem> items;
  int index;
  int remaining;
  bool finished = false;

  static int _clampIndex(List<DhikrItem> items, int value) {
    if (items.isEmpty) return 0;
    return value.clamp(0, items.length - 1);
  }

  static int _clampRemaining(List<DhikrItem> items, AzkarProgress? resume) {
    if (items.isEmpty) return 0;
    final idx = _clampIndex(items, resume?.index ?? 0);
    final full = items[idx].repeat;
    final saved = resume?.remaining ?? full;
    return saved.clamp(1, full);
  }

  DhikrItem get current => items[index];

  /// نسبة إنجاز القسم كاملاً (0..1) بحساب التكرارات.
  double get progress {
    final total = items.fold<int>(0, (sum, item) => sum + item.repeat);
    if (total == 0) return 0;
    var done = 0;
    for (var i = 0; i < index; i++) {
      done += items[i].repeat;
    }
    done += current.repeat - remaining;
    if (finished) done = total;
    return done / total;
  }

  AzkarProgress get snapshot =>
      AzkarProgress(index: index, remaining: remaining);

  /// ضغطة واحدة: تنقص العدّاد، وعند الصفر تنتقل للتالي أو تنهي القسم.
  TapResult tap() {
    if (finished) return TapResult.finished;
    if (remaining > 1) {
      remaining--;
      return TapResult.counted;
    }
    // remaining == 1: هذه الضغطة تكمل الذكر الحالي.
    if (index >= items.length - 1) {
      remaining = 0;
      finished = true;
      return TapResult.finished;
    }
    index++;
    remaining = current.repeat;
    return TapResult.advanced;
  }

  /// إعادة عدّاد الذكر الحالي فقط.
  void resetCurrent() {
    remaining = current.repeat;
    finished = false;
  }

  /// إعادة القسم من أوله.
  void restart() {
    index = 0;
    remaining = items.first.repeat;
    finished = false;
  }

  /// تخطّي للذكر التالي يدوياً (دون احتساب إكمال).
  bool next() {
    if (index >= items.length - 1) return false;
    index++;
    remaining = current.repeat;
    finished = false;
    return true;
  }

  /// رجوع للذكر السابق.
  bool previous() {
    if (index <= 0) return false;
    index--;
    remaining = current.repeat;
    finished = false;
    return true;
  }
}
