/// أساس رمضان الحسابي — Dart خالص، أوفلاين، بلا شبكة ولا مكتبات.
///
/// **صدق الهجري هنا، وهو أهم سطر في الملف:** هذا التقويم الهجري
/// الحسابي الجدولي المدني (tabular/civil Islamic calendar كما في
/// Reingold & Dershowitz, *Calendrical Calculations*): بداية
/// 1 محرم 1هـ = اليوم اليولياني 1948440 (الجمعة 16 يوليو 622
/// يولياني)، سنة 354 يوماً و355 في 11 سنة كبيسة من كل 30، والشهور
/// الفردية 30 والزوجية 29 وذو الحجة 30 في الكبيسة. **ليس رؤية
/// هلال ولا إعلان دار إفتاء ولا تقويم أم القرى**، وقد يختلف عن
/// المُعلن بيوم. لذلك ضبط الرؤية [offsetDays] جزء من الواجهة لا
/// زينة، وكل عرض مشتق منه يُوسم «حسابي/متوقع» في الواجهة.
///
/// المراسي الفعلية لهذه الخوارزمية (مثبتة في الاختبار، لا مزوّرة
/// لتطابق مصدرين معاً لأنهما لا يتطابقان):
/// - رمضان 1448هـ حسابياً **الاثنين 8 فبراير 2027** — وهو التوقع
///   الفلكي نفسه الذي بُنيت عليه خطة 2.1، وغير رسمي بعد، والرؤية
///   قد تحرّكه يوماً.
/// - 20 ديسمبر 2026 حسابياً **10 رجب 1448**، بينما أظهر Aladhan
///   في لقطة عرفات ذلك اليوم **11 رجب**. فرق يوم واحد حقيقي بين
///   الجدولي ومصدر Aladhan، لا يُخفى: اخترنا المدني الجدولي لأنه
///   المرجع الموثق القياسي ولأنه يعطي غرة رمضان المتوقعة نفسها،
///   ومن أراد مطابقة إعلان بلده يضبط الإزاحة بيده (هنا ‎-1‎ يطابق
///   لقطة Aladhan). حدّ معلن: تاريخ الرئيسية القادم من Aladhan قد
///   يختلف يوماً عن تاريخ شاشة رمضان حتى يُضبط أو يُوحَّد المصدران
///   بقرار لاحق — لا نوحّده صامتاً هنا.
///
/// **دلالة [offsetDays] واحدة في الملف كله:** الموجب يعني أن الشهر
/// الهجري أُعلن متأخراً عن الحسابي، فتبدأ الشهور بعدد الأيام نفسه
/// متأخرة ميلادياً (رمضان 1448 بـ‎+1‎ يبدأ 9 فبراير، وبـ‎-1‎ يبدأ
/// 7 فبراير). الواجهة تسأل المستخدم بهذه اللغة («أُعلن عندي
/// متأخراً/مبكراً») لا برقم مجرد.
///
/// طول رمضان الجدولي 30 دائماً (شهر فردي)، والرؤية قد تجعله 29.
/// [RamadanStatus.monthLength] إذن **طول حسابي معلن لا حقيقة**،
/// والدوال المشتقة (قمر، وترية، عشر أواخر) تقبل 29 كما تقبل 30
/// حتى لا تنهار واجهة إن أُعلن 29 وضُبطت الإزاحة، لكن لا شيء هنا
/// يتنبأ بأن الشهر 29.
library;

import 'dart:math' as math;

/// تاريخ هجري مهيكل بحقول، لا نص فقط.
class HijriDate {
  const HijriDate({
    required this.year,
    required this.month,
    required this.day,
  })  : assert(month >= 1 && month <= 12),
        assert(day >= 1 && day <= 30);

  final int year;

  /// 1 = محرم … 9 = رمضان … 12 = ذو الحجة.
  final int month;
  final int day;

  static const List<String> monthNames = [
    'محرم',
    'صفر',
    'ربيع الأول',
    'ربيع الآخر',
    'جمادى الأولى',
    'جمادى الآخرة',
    'رجب',
    'شعبان',
    'رمضان',
    'شوال',
    'ذو القعدة',
    'ذو الحجة',
  ];

  String get monthName => monthNames[month - 1];

  /// «10 رجب 1448 هـ» — بلا ادعاء رؤية؛ وسم «حسابي» مسؤولية الواجهة
  /// حيث يلزم، لا يُلصق بكل تاريخ حتى لا يصير ضجيجاً.
  String get label => '$day $monthName $year هـ';

  @override
  bool operator ==(Object other) =>
      other is HijriDate &&
      other.year == year &&
      other.month == month &&
      other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() => label;
}

/// بداية التقويم المدني الجدولي باليوم اليولياني.
const int _islamicEpochJdn = 1948440;

/// اليوم اليولياني لتاريخ ميلادي (التاريخ وحده، الوقت يُتجاهل).
int _gregorianToJdn(int year, int month, int day) {
  final a = (14 - month) ~/ 12;
  final y = year + 4800 - a;
  final m = month + 12 * a - 3;
  return day +
      (153 * m + 2) ~/ 5 +
      365 * y +
      y ~/ 4 -
      y ~/ 100 +
      y ~/ 400 -
      32045;
}

/// ميلادي من يوم يولياني، بتاريخ محلي بلا وقت. الحساب عبر UTC حتى
/// لا يحرّك توقيت صيفي يوماً. 1721426 هو JDN لـ1 يناير سنة 1 ميلادية.
DateTime _jdnToGregorian(int jdn) {
  final utc = DateTime.utc(1, 1, 1).add(Duration(days: jdn - 1721426));
  return DateTime(utc.year, utc.month, utc.day);
}

int _islamicToJdn(int year, int month, int day) =>
    _islamicEpochJdn -
    1 +
    (year - 1) * 354 +
    (3 + 11 * year) ~/ 30 +
    29 * (month - 1) +
    month ~/ 2 +
    day;

HijriDate _jdnToIslamic(int jdn) {
  // تقدير سنة ثم تصحيح بالحدود نفسها: لا صيغة عكسية هشة عند الحواف.
  var year = (30 * (jdn - _islamicEpochJdn)) ~/ 10646 + 1;
  while (_islamicToJdn(year + 1, 1, 1) <= jdn) {
    year++;
  }
  while (_islamicToJdn(year, 1, 1) > jdn) {
    year--;
  }
  var month = 1;
  while (month < 12 && _islamicToJdn(year, month + 1, 1) <= jdn) {
    month++;
  }
  return HijriDate(
    year: year,
    month: month,
    day: jdn - _islamicToJdn(year, month, 1) + 1,
  );
}

/// طول شهر هجري جدولياً: فردي 30، زوجي 29، ذو الحجة 30 في الكبيسة.
int hijriMonthLength(int year, int month) {
  final next = month == 12
      ? _islamicToJdn(year + 1, 1, 1)
      : _islamicToJdn(year, month + 1, 1);
  return next - _islamicToJdn(year, month, 1);
}

/// هجري حسابي لتاريخ ميلادي. [offsetDays] موجب = الشهور أُعلنت
/// متأخرة عن الحسابي (انظر ترويسة الملف)، فيُطرح من التاريخ أولاً.
HijriDate hijriFromGregorian(DateTime date, {int offsetDays = 0}) =>
    _jdnToIslamic(
      _gregorianToJdn(date.year, date.month, date.day) - offsetDays,
    );

/// ميلادي (تاريخ بلا وقت) لتاريخ هجري، بعكس [hijriFromGregorian]
/// تماماً عند الإزاحة نفسها.
DateTime gregorianFromHijri(HijriDate hijri, {int offsetDays = 0}) =>
    _jdnToGregorian(
      _islamicToJdn(hijri.year, hijri.month, hijri.day) + offsetDays,
    );

enum RamadanPhase { before, during, after }

/// حال رمضان في لحظة، من الهجري الحسابي المضبوط بالإزاحة وحدها.
///
/// قرار موثق: بعد انتهاء رمضان يشير الحال مباشرة إلى رمضان التالي
/// بـ[RamadanPhase.before] (في شوال يكون [daysUntilStart] نحو 354)،
/// و[RamadanPhase.after] محجوزة ولا تُرجَع الآن — لا حالة «انتهى»
/// معلّقة بلا موعد، والواجهة تقرر متى يصير العدّاد ذا معنى. العيد
/// لا يُعدّ هنا كحقيقة أبداً: هو برؤية دار الإفتاء.
class RamadanStatus {
  const RamadanStatus({
    required this.phase,
    required this.hijri,
    required this.ramadanDay,
    required this.daysUntilStart,
    required this.startDate,
    required this.monthLength,
  });

  final RamadanPhase phase;

  /// الهجري الحسابي لليوم نفسه، أياً كانت المرحلة.
  final HijriDate hijri;

  /// يوم رمضان 1..[monthLength] أثناء الشهر، وإلا null.
  final int? ramadanDay;

  /// أيام ميلادية كاملة حتى غرة رمضان المقصود؛ صفر أثناء الشهر.
  final int daysUntilStart;

  /// غرة رمضان المقصود ميلادياً (تاريخ بلا وقت): القادم قبل الشهر،
  /// والحالي أثناءه. حسابية مضبوطة بالإزاحة، ليست إعلاناً رسمياً.
  final DateTime startDate;

  /// الطول الحسابي الجدولي المعلن (30 لرمضان جدولياً؛ الرؤية قد
  /// تجعله 29 — انظر ترويسة الملف).
  final int monthLength;

  /// سنة رمضان المقصود الهجرية.
  int get ramadanYear => phase == RamadanPhase.during || hijri.month < 9
      ? hijri.year
      : hijri.year + 1;

  /// آخر يوم في الشهر الحسابي، للإمساكية.
  DateTime get endDate => DateTime(
      startDate.year, startDate.month, startDate.day + monthLength - 1);

  /// العشر الأواخر باليوم المدني: من 21 لآخر الشهر، 29 كان أو 30.
  bool get isLastTen => (ramadanDay ?? 0) >= 21;

  /// يوم وتري من العشر الأواخر (21/23/25/27/29) باليوم المدني.
  /// حدّ صادق: الليلة شرعاً تسبق يومها وتبدأ بمغرب ما قبله؛ هنا
  /// رقم اليوم المدني وحده، فعلى الواجهة أن تصوغ بحذر («ليلة 21
  /// تبدأ من مغرب 20») لا أن تدّعي أن نهار 21 ليلة.
  bool get isOddNight {
    final day = ramadanDay;
    return day != null && oddNights(monthLength).contains(day);
  }
}

/// حال رمضان عند [now] (يومه المدني المحلي؛ الوقت لا يغيّر اليوم).
RamadanStatus ramadanStatus(DateTime now, {int offsetDays = 0}) {
  final today = DateTime(now.year, now.month, now.day);
  final hijri = hijriFromGregorian(today, offsetDays: offsetDays);
  if (hijri.month == 9) {
    return RamadanStatus(
      phase: RamadanPhase.during,
      hijri: hijri,
      ramadanDay: hijri.day,
      daysUntilStart: 0,
      startDate: gregorianFromHijri(
        HijriDate(year: hijri.year, month: 9, day: 1),
        offsetDays: offsetDays,
      ),
      monthLength: hijriMonthLength(hijri.year, 9),
    );
  }
  // قبل رمضان هذه السنة، أو بعد رمضانها فالتالي (قرار موثق أعلاه).
  final year = hijri.month < 9 ? hijri.year : hijri.year + 1;
  final start = gregorianFromHijri(
    HijriDate(year: year, month: 9, day: 1),
    offsetDays: offsetDays,
  );
  return RamadanStatus(
    phase: RamadanPhase.before,
    hijri: hijri,
    ramadanDay: null,
    // فارق تواريخ لا مدد: عبر توقيت صيفي اليوم ليس 24 ساعة دائماً.
    daysUntilStart: DateTime.utc(start.year, start.month, start.day)
        .difference(DateTime.utc(today.year, today.month, today.day))
        .inDays,
    startDate: start,
    monthLength: hijriMonthLength(year, 9),
  );
}

/// إضاءة قمر تزيينية تقريبية 0..1 من يوم الشهر وحده: هلال رفيع
/// أوله، بدر في منتصفه، ثم ينقص. **ليست رصداً ولا دليل رؤية ولا
/// حساباً فلكياً** (قاعدة «لا كذب بصري»)، وتُعرض كذلك.
double moonIllumination(int day, int monthLength) {
  if (monthLength <= 0) return 0;
  final clamped = day.clamp(1, monthLength);
  return (1 - math.cos(2 * math.pi * (clamped - 1) / monthLength)) / 2;
}

/// ما فات من يوم الصيام 0..1 بين فجر ومغرب حقيقيين من مواقيت
/// المستخدم: قبل الفجر صفر، وعند المغرب وبعده واحد. مواقيت مستحيلة
/// الترتيب ترجع صفراً بدل نسبة مخترعة.
double fastingProgress({
  required DateTime fajr,
  required DateTime maghrib,
  required DateTime now,
}) {
  final total = maghrib.difference(fajr).inSeconds;
  if (total <= 0) return 0;
  return (now.difference(fajr).inSeconds / total).clamp(0.0, 1.0);
}

/// أرقام الليالي الوترية في العشر الأواخر داخل طول الشهر فعلاً:
/// 21/23/25/27/29، ولا 29 في شهر من 28 (لا يوجد، لكن لا اختراع).
List<int> oddNights(int monthLength) => [
      for (final night in const [21, 23, 25, 27, 29])
        if (night <= monthLength) night,
    ];

/// تقدم ختمة بالأجزاء 1..30: ما أُنجز، وأين يقف الآن إن اختار.
///
/// بلا عقاب بقرار فلسفة رفيق: لا سلاسل، لا دَين متراكم، لا «فشل»،
/// وإلغاء جزء فعل عادي كتعليمه. لا تواريخ ولا إحصاءات جلد هنا؛
/// السجل أصغر ما يفي بالحاجة ويعيش في المخزن المحمي والنسخة.
class KhatmaState {
  const KhatmaState({
    this.completedJuz = const {},
    this.currentJuz,
  });

  /// أجزاء منجزة 1..30. من يبني مباشرة مسؤول عن النطاق؛ [toggleJuz]
  /// و[fromJson] يحرسانه، وهما طريقا التطبيق الفعليان.
  final Set<int> completedJuz;

  /// الجزء الذي يقف عنده 1..30، أو null إن لم يختر.
  final int? currentJuz;

  int get completedCount => completedJuz.length;
  bool get isComplete => completedJuz.length >= 30;

  static bool isValidJuz(int juz) => juz >= 1 && juz <= 30;

  /// تعليم جزء أو إلغاؤه. رقم خارج 1..30 يرجع الحالة كما هي،
  /// فلا يكتب خطأ واجهة بيانات مستحيلة.
  KhatmaState toggleJuz(int juz) {
    if (!isValidJuz(juz)) return this;
    final next = Set<int>.of(completedJuz);
    if (!next.remove(juz)) next.add(juz);
    return KhatmaState(completedJuz: next, currentJuz: currentJuz);
  }

  KhatmaState withCurrentJuz(int? juz) => KhatmaState(
        completedJuz: completedJuz,
        currentJuz: juz != null && isValidJuz(juz) ? juz : null,
      );

  Map<String, dynamic> toJson() => {
        'completedJuz': completedJuz.toList()..sort(),
        'currentJuz': currentJuz,
      };

  /// فكّ صارم لسجل محمي: أي مستحيل (جزء خارج 1..30، تكرار، نوع
  /// خاطئ) يرجع null فيرفضه تحقق المخزن وتُجرَّب الخانة الأخرى،
  /// بدل تقديم ختمة نصف مخترعة. حقول زائدة تُتجاهل.
  static KhatmaState? fromJson(Map<String, dynamic> json) {
    final raw = json['completedJuz'];
    if (raw is! List) return null;
    final completed = <int>{};
    for (final item in raw) {
      if (item is! int || !isValidJuz(item) || !completed.add(item)) {
        return null;
      }
    }
    final current = json['currentJuz'];
    if (current != null && (current is! int || !isValidJuz(current))) {
      return null;
    }
    return KhatmaState(completedJuz: completed, currentJuz: current as int?);
  }

  @override
  bool operator ==(Object other) =>
      other is KhatmaState &&
      other.currentJuz == currentJuz &&
      other.completedJuz.length == completedJuz.length &&
      other.completedJuz.containsAll(completedJuz);

  @override
  int get hashCode =>
      Object.hash(currentJuz, Object.hashAllUnordered(completedJuz));
}
