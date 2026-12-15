/// ذكر يومي موثّق: نص ثابت بمصدره، يتبدل حسب اليوم.
/// كل الأذكار هنا صحيحة من البخاري/مسلم مع الرقم — لا نص غير موثّق.
class DailyDhikr {
  const DailyDhikr({
    required this.text,
    required this.virtue,
    required this.source,
  });

  final String text;
  final String virtue;

  /// الدرجة والمصدر والرقم.
  final String source;
}

const List<DailyDhikr> dailyAdhkar = [
  DailyDhikr(
    text: 'سبحان الله وبحمده',
    virtue: 'من قالها مائة مرة حُطّت خطاياه وإن كانت مثل زبد البحر',
    source: 'صحيح — البخاري 6405، مسلم 2692',
  ),
  DailyDhikr(
    text: 'لا إله إلا الله وحده لا شريك له، له الملك وله الحمد وهو على كل شيء قدير',
    virtue: 'من قالها مائة مرة كانت له عدل عشر رقاب، وكُتبت له مائة حسنة',
    source: 'صحيح — البخاري 3293، مسلم 2691',
  ),
  DailyDhikr(
    text: 'اللهم صلِّ وسلِّم على نبينا محمد',
    virtue: 'من صلّى عليَّ صلاة صلّى الله عليه بها عشرًا',
    source: 'صحيح — مسلم 408',
  ),
  DailyDhikr(
    text: 'أستغفر الله وأتوب إليه',
    virtue: 'كان النبي ﷺ يستغفر الله ويتوب إليه في اليوم أكثر من سبعين مرة',
    source: 'صحيح — البخاري 6307',
  ),
  DailyDhikr(
    text: 'لا حول ولا قوة إلا بالله',
    virtue: 'كنز من كنوز الجنة',
    source: 'صحيح — البخاري 4205، مسلم 2704',
  ),
  DailyDhikr(
    text: 'سبحان الله، والحمد لله، ولا إله إلا الله، والله أكبر',
    virtue: 'أحب الكلام إلى الله أربع',
    source: 'صحيح — مسلم 2695',
  ),
  DailyDhikr(
    text: 'سبحان الله وبحمده، سبحان الله العظيم',
    virtue: 'كلمتان خفيفتان على اللسان، ثقيلتان في الميزان، حبيبتان إلى الرحمن',
    source: 'صحيح — البخاري 6406، مسلم 2694',
  ),
];

/// ذكر اليوم: يتبدل كل يوم بالتناوب على القائمة الموثّقة.
DailyDhikr dhikrOfDay(DateTime date) {
  final dayIndex = DateTime(date.year, date.month, date.day)
      .difference(DateTime(date.year))
      .inDays;
  return dailyAdhkar[dayIndex % dailyAdhkar.length];
}
