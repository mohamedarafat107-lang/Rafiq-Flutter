/// نموذج صلاة واحدة بوقتها، ونموذج مواقيت يوم كامل.
/// منفصل عن الواجهة حتى تبني مرحلة المواقيت القادمة عليه.
class PrayerTime {
  const PrayerTime({required this.name, required this.time});

  /// اسم الصلاة بالعربية (الفجر، الظهر، ...).
  final String name;

  /// وقت الصلاة اليوم بالتوقيت المحلي.
  final DateTime time;
}

class DayPrayers {
  const DayPrayers({
    required this.prayers,
    required this.cityLabel,
    required this.isDemo,
    this.hijriLabel,
  });

  /// الصلوات الخمس مرتبة: الفجر، الظهر، العصر، المغرب، العشاء.
  final List<PrayerTime> prayers;

  /// اسم المدينة المعروض بوضوح للمستخدم (القاهرة حالياً).
  final String cityLabel;

  /// true عند فشل الشبكة: البيانات تجريبية ويجب وسمها صراحة،
  /// ولا تُعرض أبداً باعتبارها مواقيت فعلية.
  final bool isDemo;

  /// التاريخ الهجري بصيغة عربية، أو null عند تعذر جلبه.
  final String? hijriLabel;

  /// الصلاة القادمة ووقتها، مع الانتقال لفجر الغد بعد العشاء.
  ({PrayerTime prayer, bool isTomorrow}) nextPrayer(DateTime now) {
    for (final prayer in prayers) {
      if (prayer.time.isAfter(now)) {
        return (prayer: prayer, isTomorrow: false);
      }
    }
    final fajr = prayers.first;
    return (
      prayer: PrayerTime(
        name: fajr.name,
        time: fajr.time.add(const Duration(days: 1)),
      ),
      isTomorrow: true,
    );
  }
}
