/// نماذج الأذكار ومنطق جلسة العدّ (المرحلة الرابعة).
/// منطق الجلسة Dart خالص بلا واجهة حتى يُختبر بسهولة.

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

  factory CompletionRecord.fromJson(Map<String, dynamic> json) {
    return CompletionRecord(
      categoryId: json['categoryId'] as String? ?? '',
      categoryTitle: json['categoryTitle'] as String? ?? '',
      completedAt:
          DateTime.tryParse(json['completedAt'] as String? ?? '') ??
              DateTime.now(),
    );
  }
}

/// تقدم محفوظ داخل قسم: موضع الذكر الحالي وما تبقّى من عدّه.
class AzkarProgress {
  const AzkarProgress({required this.index, required this.remaining});

  final int index;
  final int remaining;

  Map<String, dynamic> toJson() => {'index': index, 'remaining': remaining};

  factory AzkarProgress.fromJson(Map<String, dynamic> json) {
    return AzkarProgress(
      index: (json['index'] as num?)?.toInt() ?? 0,
      remaining: (json['remaining'] as num?)?.toInt() ?? 1,
    );
  }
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

  factory AzkarReminderSettings.fromJson(Map<String, dynamic> json) {
    return AzkarReminderSettings(
      morningEnabled: json['morningEnabled'] as bool? ?? false,
      morningHour: (json['morningHour'] as num?)?.toInt() ?? 6,
      morningMinute: (json['morningMinute'] as num?)?.toInt() ?? 0,
      eveningEnabled: json['eveningEnabled'] as bool? ?? false,
      eveningHour: (json['eveningHour'] as num?)?.toInt() ?? 17,
      eveningMinute: (json['eveningMinute'] as num?)?.toInt() ?? 0,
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
