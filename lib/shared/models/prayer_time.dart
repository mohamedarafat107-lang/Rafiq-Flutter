import '../../features/prayer/prayer_models.dart';

/// نموذج صلاة واحدة بوقتها، ونموذج مواقيت يوم كامل (المرحلة السادسة:
/// ستة أوقات شاملة الشروق، بتاريخ اليوم ومصدر البيانات صراحة).
class PrayerTime {
  const PrayerTime({required this.key, required this.time});

  final PrayerKey key;

  /// وقت الصلاة بالتوقيت المحلي للجهاز.
  final DateTime time;

  String get name => key.arabicName;
}

/// مصدر مواقيت معروضة — يُوسم في الواجهة دائماً بصدق.
enum PrayerTimesSource {
  /// جُلبت الآن من Aladhan.
  network,

  /// من التخزين المحلي (نفس الموقع والإعدادات) لعدم توفر الشبكة.
  cache,

  /// بيانات تجريبية عند تعذر الشبكة والتخزين معاً — ليست مواقيت فعلية.
  demo,
}

/// سبب فشل تحديث المواقيت — يُميَّز في الواجهة بصدق (E5): خطأ سيرفر
/// المواقيت ليس انقطاع نت عند المستخدم، والعكس.
enum PrayerFetchFailure {
  /// السيرفر ردّ لكن بخطأ (مثل 500 من Aladhan) أو بيانات غير صالحة.
  serverError,

  /// لم يصل الطلب أصلاً: لا اتصال، أو مهلة منتهية، أو خطأ شبكة.
  noConnection,
}

class DayPrayers {
  const DayPrayers({
    required this.date,
    required this.prayers,
    required this.cityLabel,
    required this.source,
    this.hijriLabel,
    this.hijriDay,
  });

  /// تاريخ هذا اليوم (بدون وقت) — المواقيت المخزنة لا تُعرض كأنها اليوم
  /// إلا إذا طابق تاريخها تاريخ اليوم فعلاً.
  final DateTime date;

  /// الأوقات الستة مرتبة: فجر، شروق، ظهر، عصر، مغرب، عشاء.
  final List<PrayerTime> prayers;

  /// اسم الموقع المعروض بوضوح (محافظة مختارة أو «موقعي الحالي»).
  final String cityLabel;

  final PrayerTimesSource source;

  /// التاريخ الهجري بصيغة عربية، أو null عند تعذر جلبه.
  final String? hijriLabel;

  /// رقم اليوم الهجري لعرضه في تقويم الشهر.
  final int? hijriDay;

  bool get isDemo => source == PrayerTimesSource.demo;
  bool get isCached => source == PrayerTimesSource.cache;

  PrayerTime? prayerOf(PrayerKey key) {
    for (final prayer in prayers) {
      if (prayer.key == key) return prayer;
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
    'date': _dateKey(date),
    'cityLabel': cityLabel,
    'hijriLabel': hijriLabel,
    'hijriDay': hijriDay,
    'prayers': [
      for (final prayer in prayers)
        {
          'key': prayer.key.name,
          'hour': prayer.time.hour,
          'minute': prayer.time.minute,
        },
    ],
  };

  factory DayPrayers.fromJson(
    Map<String, dynamic> json, {
    required PrayerTimesSource source,
  }) {
    final parts = (json['date'] as String).split('-');
    final date = DateTime(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
    final prayers = <PrayerTime>[];
    for (final raw in (json['prayers'] as List? ?? const [])) {
      final map = Map<String, dynamic>.from(raw as Map);
      final key = PrayerKey.fromName(map['key'] as String? ?? '');
      if (key == null) continue;
      prayers.add(
        PrayerTime(
          key: key,
          time: DateTime(
            date.year,
            date.month,
            date.day,
            (map['hour'] as num).toInt(),
            (map['minute'] as num).toInt(),
          ),
        ),
      );
    }
    prayers.sort((a, b) => a.key.index.compareTo(b.key.index));
    return DayPrayers(
      date: date,
      prayers: prayers,
      cityLabel: json['cityLabel'] as String? ?? '',
      source: source,
      hijriLabel: json['hijriLabel'] as String?,
      hijriDay: (json['hijriDay'] as num?)?.toInt(),
    );
  }

  static String _dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}

/// نتيجة جلب مواقيت عدة أيام متتالية (اليوم + أيام قادمة للجدولة والويدجت).
class PrayerDaysData {
  const PrayerDaysData({
    required this.days,
    required this.source,
    this.fetchedAt,
    this.failure,
  });

  /// أيام مرتبة تصاعدياً بالتاريخ، أولها اليوم عادة.
  final List<DayPrayers> days;
  final PrayerTimesSource source;

  /// وقت جلب البيانات من الشبكة (أو وقت تخزينها إن كانت من التخزين).
  final DateTime? fetchedAt;

  /// سبب فشل آخر تحديث إن كانت البيانات محفوظة أو تجريبية، وإلا null.
  final PrayerFetchFailure? failure;

  DayPrayers? dayOf(DateTime date) {
    for (final day in days) {
      if (day.date.year == date.year &&
          day.date.month == date.month &&
          day.date.day == date.day) {
        return day;
      }
    }
    return null;
  }

  DayPrayers get todayOrFirst => dayOf(DateTime.now()) ?? days.first;
}
