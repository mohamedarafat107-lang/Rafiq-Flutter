/// مرآة Dart نقية لمنطق تصميم الويدجت في مزود Kotlin (مرحلة 2)،
/// حتى تُختبر السماء والتمييز آلياً كما في مرآة مرحلة 1. أي تغيير
/// هنا يجب أن يقابله التغيير نفسه في `RafiqPrayerWidgetProvider.kt`.
library;

import 'prayer_models.dart';

/// فترة يوم الويدجت — بحدود مواقيت اليوم نفسه، لا بساعات ثابتة
/// مخمّنة. الصور أربع (ليل/فجر/نهار/غروب): golden وfriday بصورة
/// الغروب الدافئة في Kotlin.
enum WidgetSky { night, dawn, day, golden, sunset, friday }

/// الجمعة ذهبية دافئة في نهارها (من الشروق للمغرب)؛ فجرها وليلها
/// يبقيان فجراً وليلاً، فالإحساس لا يمحو الوقت.
WidgetSky widgetSky(DateTime now, Map<PrayerKey, DateTime> today) {
  final fajr = today[PrayerKey.fajr]!;
  final sunrise = today[PrayerKey.sunrise]!;
  final asr = today[PrayerKey.asr]!;
  final maghrib = today[PrayerKey.maghrib]!;
  final isha = today[PrayerKey.isha]!;
  if (now.isBefore(fajr)) return WidgetSky.night;
  if (now.isBefore(sunrise)) return WidgetSky.dawn;
  if (now.isBefore(maghrib)) {
    if (now.weekday == DateTime.friday) return WidgetSky.friday;
    return now.isBefore(asr) ? WidgetSky.day : WidgetSky.golden;
  }
  if (now.isBefore(isha)) return WidgetSky.sunset;
  return WidgetSky.night;
}

/// عمود اليوم المميز ذهبياً: القادمة إن كانت من صلوات اليوم نفسه
/// فقط. قادمة غد (فجر الغد بعد العشاء) لا تلوّن عمود فجر اليوم،
/// فالوقت المعروض في العمود وقت اليوم لا الغد.
PrayerKey? widgetHighlightedKey(
  Map<PrayerKey, DateTime> today,
  int? nextEpochMillis,
) {
  if (nextEpochMillis == null) return null;
  for (final entry in today.entries) {
    if (entry.key.isObligatory &&
        entry.value.millisecondsSinceEpoch == nextEpochMillis) {
      return entry.key;
    }
  }
  return null;
}

/// تخطيط مضغوط تحت هذا الارتفاع (dp)؛ الست ظاهرة في الحالين،
/// والمنكمش الصورة والعدّاد لا المواقيت. رُفعت من 210 في 2.0.16
/// لأن الصورة الفوتوغرافية والعدّاد الكبير يحتاجان ارتفاعاً.
const widgetCompactBelowDp = 240;

bool widgetUseCompact(int? minHeightDp) =>
    minHeightDp != null && minHeightDp > 0 && minHeightDp < widgetCompactBelowDp;
