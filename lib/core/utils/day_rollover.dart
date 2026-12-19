/// منطق عبور منتصف الليل في الواجهات (E12) — Dart خالص قابل للاختبار.
///
/// البيانات نفسها سليمة أصلاً (أيام بتاريخها الفعلي، والويدجت أُثبتت
/// هاتفياً)؛ العيب كان عرضاً فقط: شاشة مفتوحة أو مستأنَفة عبر منتصف
/// الليل تُبقي اليوم المختار والتاريخ وذكر اليوم على أمس حتى إعادة
/// بناء صدفية. القاعدة هنا واحدة وصادقة:
///
/// - كان المختار «اليوم» قبل العبور ← ينتقل لليوم الجديد.
/// - كان المستخدم متنقلاً ليوم آخر عمداً ← يبقى مكانه؛ لا نخطف تصفحه،
///   وتسمية «اليوم» وحدها تتجدد لأنها تُحسب من التاريخ الحالي.
/// - قفزة ساعة للخلف أو للأمام أكثر من يوم تُعامل بالقاعدة نفسها:
///   المقارنة بالتاريخين الفعليين لا بفارق مفترض.

library;

/// التاريخ وحده من لحظة، بلا وقت.
DateTime dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

bool sameDate(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// اليوم المختار بعد فحص العبور: [previousToday] هو «اليوم» كما عرفته
/// الشاشة آخر مرة، و[currentToday] اليوم الفعلي الآن. إن لم يتغير
/// اليوم، أو كان المختار يوماً آخر عمداً، يرجع [selected] كما هو.
DateTime selectedDateAfterRollover({
  required DateTime selected,
  required DateTime previousToday,
  required DateTime currentToday,
}) {
  if (sameDate(previousToday, currentToday)) return selected;
  if (sameDate(selected, previousToday)) return dateOnly(currentToday);
  return selected;
}

/// هل يجب أن يتبع تقويم الشهر انتقالَ اليوم المختار؟ فقط إن كان
/// الشهر المعروض هو شهر المختار القديم نفسه؛ من كان يتصفح شهراً آخر
/// عمداً يبقى فيه.
bool visibleMonthFollowsRollover({
  required DateTime visibleMonth,
  required DateTime oldSelected,
  required DateTime newSelected,
}) {
  if (sameDate(oldSelected, newSelected)) return false;
  return visibleMonth.year == oldSelected.year &&
      visibleMonth.month == oldSelected.month;
}
