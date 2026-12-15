/// نماذج القرآن الكريم — منفصلة عن الواجهة والخدمة حتى يسهل
/// إضافة بحث الآيات لاحقاً دون تغيير الشاشات.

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

  factory ReadingPosition.fromJson(Map<String, dynamic> json) =>
      ReadingPosition(
        surahNumber: json['surahNumber'] as int,
        surahName: json['surahName'] as String? ?? '',
        ayahNumber: json['ayahNumber'] as int? ?? 1,
      );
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

  factory QuranFavorite.fromJson(Map<String, dynamic> json) => QuranFavorite(
        surahNumber: json['surahNumber'] as int,
        surahName: json['surahName'] as String? ?? '',
        ayahNumber: json['ayahNumber'] as int?,
      );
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
