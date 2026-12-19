/// نماذج القرآن الكريم — منفصلة عن الواجهة والخدمة حتى يسهل
/// إضافة بحث الآيات لاحقاً دون تغيير الشاشات.

import '../../core/utils/tolerant_json.dart';

/// بيانات سورة واحدة كما تأتي من AlQuran Cloud.
class SurahInfo {
  const SurahInfo({
    required this.number,
    required this.name,
    required this.englishName,
    required this.numberOfAyahs,
    required this.revelationType,
  });

  final int number;

  /// الاسم بالعربية كما في المصدر (مثال: سُورَةُ ٱلْفَاتِحَةِ).
  final String name;
  final String englishName;
  final int numberOfAyahs;

  /// 'Meccan' أو 'Medinan' كما في المصدر.
  final String revelationType;

  bool get isMeccan => revelationType == 'Meccan';
  String get revelationLabel => isMeccan ? 'مكية' : 'مدنية';

  /// الاسم دون كلمة «سورة» للعرض المختصر.
  String get shortName => name.replaceFirst('سُورَةُ ', '').trim();

  factory SurahInfo.fromJson(Map<String, dynamic> json) => SurahInfo(
        number: json['number'] as int,
        name: json['name'] as String,
        englishName: json['englishName'] as String? ?? '',
        numberOfAyahs: json['numberOfAyahs'] as int,
        revelationType: json['revelationType'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'number': number,
        'name': name,
        'englishName': englishName,
        'numberOfAyahs': numberOfAyahs,
        'revelationType': revelationType,
      };

  /// المساواة برقم السورة حتى يستقر مفتاح FutureProvider.family
  /// ولا يُعاد جلب النص عند إنشاء نسخة جديدة من نفس البيانات.
  @override
  bool operator ==(Object other) =>
      other is SurahInfo && other.number == number;

  @override
  int get hashCode => number.hashCode;
}

/// آية واحدة بنصها العثماني كما في المصدر، دون أي تعديل.
class Ayah {
  const Ayah({required this.numberInSurah, required this.text, this.juz});

  final int numberInSurah;
  final String text;
  final int? juz;

  factory Ayah.fromJson(Map<String, dynamic> json) => Ayah(
        numberInSurah: json['numberInSurah'] as int,
        text: json['text'] as String,
        juz: json['juz'] as int?,
      );

  Map<String, dynamic> toJson() => {
        'numberInSurah': numberInSurah,
        'text': text,
        if (juz != null) 'juz': juz,
      };
}

/// نص سورة كامل. [fromCache] يعني عُرض من التخزين المحلي دون شبكة.
class SurahText {
  const SurahText({
    required this.info,
    required this.ayahs,
    this.fromCache = false,
  });

  final SurahInfo info;
  final List<Ayah> ayahs;
  final bool fromCache;

  /// النص كامل فقط إن طابق عدد الآيات بيانات السورة.
  bool get isComplete => ayahs.length == info.numberOfAyahs;
}

/// آخر موضع قراءة محفوظ.
class ReadingPosition {
  const ReadingPosition({
    required this.surahNumber,
    required this.surahName,
    required this.ayahNumber,
  });

  final int surahNumber;
  final String surahName;
  final int ayahNumber;

  Map<String, dynamic> toJson() => {
        'surahNumber': surahNumber,
        'surahName': surahName,
        'ayahNumber': ayahNumber,
      };

  /// قراءة محفوظ متسامحة (E11): رقم سورة خارج 1..114 أو بنوع خاطئ
  /// يعني موضعاً لا معنى له فيرجع null، وآية تالفة ترجع 1 واسم
  /// تالف يرجع فارغاً — الحقل وحده، لا رمي يسقط القراءة كلها.
  /// الموضع السليم يمر كما هو بتاتاً.
  static ReadingPosition? tryFromJson(Object? value) {
    final json = jsonMap(value);
    if (json == null) return null;
    final surah = jsonInt(json['surahNumber']);
    if (surah == null || surah < 1 || surah > 114) return null;
    final ayah = jsonInt(json['ayahNumber']);
    return ReadingPosition(
      surahNumber: surah,
      surahName: jsonString(json['surahName']) ?? '',
      ayahNumber: ayah == null || ayah < 1 ? 1 : ayah,
    );
  }

  factory ReadingPosition.fromJson(Map<String, dynamic> json) =>
      tryFromJson(json) ??
      const ReadingPosition(surahNumber: 1, surahName: '', ayahNumber: 1);
}

/// عنصر مفضلة: سورة كاملة (ayahNumber = null) أو موضع آية.
class QuranFavorite {
  const QuranFavorite({
    required this.surahNumber,
    required this.surahName,
    this.ayahNumber,
  });

  final int surahNumber;
  final String surahName;
  final int? ayahNumber;

  String get key => '$surahNumber:${ayahNumber ?? 0}';
  String get label =>
      ayahNumber == null ? surahName : '$surahName — آية $ayahNumber';

  Map<String, dynamic> toJson() => {
        'surahNumber': surahNumber,
        'surahName': surahName,
        'ayahNumber': ayahNumber,
      };

  /// عنصر مفضلة محفوظ (E11): سورة خارج 1..114 أو بنوع خاطئ تُسقط
  /// هذا العنصر وحده (null) لا المفضلة كلها، وآية تالفة ترجع null
  /// (سورة كاملة) واسم تالف فارغاً. السليم يمر كما هو بتاتاً.
  static QuranFavorite? tryFromJson(Object? value) {
    final json = jsonMap(value);
    if (json == null) return null;
    final surah = jsonInt(json['surahNumber']);
    if (surah == null || surah < 1 || surah > 114) return null;
    final ayah = jsonInt(json['ayahNumber']);
    return QuranFavorite(
      surahNumber: surah,
      surahName: jsonString(json['surahName']) ?? '',
      ayahNumber: ayah == null || ayah < 1 ? null : ayah,
    );
  }

  factory QuranFavorite.fromJson(Map<String, dynamic> json) =>
      tryFromJson(json) ?? const QuranFavorite(surahNumber: 1, surahName: '');
}

/// نتيجة بحث آية — بنية جاهزة لبحث الآيات مستقبلاً.
class AyahSearchResult {
  const AyahSearchResult({
    required this.surahNumber,
    required this.surahName,
    required this.ayahNumber,
    required this.text,
  });

  final int surahNumber;
  final String surahName;
  final int ayahNumber;
  final String text;
}
