import 'dart:convert';

/// قراءة متسامحة حقلاً حقلاً للبيانات المحفوظة (E11) — Dart خالص.
///
/// القاعدة الحاكمة: نوع خاطئ أو قيمة مستحيلة في حقل واحد تعني
/// افتراضيَّ هذا الحقل وحده، ولا تسقط السجل ولا الملف كله أبداً.
/// لا تحويل صارم (`as String?` ونحوه) على بيانات محفوظة: التحويل
/// الصارم يرمي عند أول نوع خاطئ، وكان يسقط إعدادات الصلاة كلها
/// للافتراضي (القاهرة) بسبب حقل واحد.
///
/// أما جذر JSON غير القابل للقراءة أصلاً (نص مقطوع أو نوع جذر خاطئ)
/// فليس «حقلاً تالفاً»: قد يحمل سجلات سليمة كثيرة لا نستطيع رؤيتها،
/// لذلك يرمي [FormatException] هنا ويُعامل فشلَ تحميل عند المستدعي،
/// فلا تُكتب حالة فارغة أو افتراضية فوقه (انظر load_gate.dart).
/// القيم السليمة تمر كما هي بتاتاً: لا قصّ ولا تقريب ولا تحويل نوع
/// إلا ما كان قائماً أصلاً في النماذج.

/// نص إن كان نصاً فعلاً، وإلا null (لا تحويل أرقام/قيم أخرى لنص).
String? jsonString(Object? value) => value is String ? value : null;

/// قيمة منطقية إن كانت كذلك فعلاً، وإلا [fallback].
bool jsonBool(Object? value, bool fallback) => value is bool ? value : fallback;

/// عدد صحيح من رقم منتهٍ فقط. نص رقمي أو NaN أو لانهاية = null،
/// فالنوع الخاطئ افتراضيُّ الحقل لا تخمين.
int? jsonInt(Object? value) =>
    value is num && value.isFinite ? value.toInt() : null;

/// عدد عشري من رقم منتهٍ فقط، وإلا null.
double? jsonDouble(Object? value) =>
    value is num && value.isFinite ? value.toDouble() : null;

/// عدد صحيح داخل [min]..[max] بالقصّ (للفروق والدقائق التي كان
/// قصّها قائماً)، أو [fallback] عند نوع خاطئ.
int jsonIntClamped(Object? value, int fallback, int min, int max) =>
    (jsonInt(value) ?? fallback).clamp(min, max);

/// عدد صحيح إن كان داخل النطاق فعلاً، وإلا [fallback] دون قصّ:
/// ساعة 99 ليست 23، فالمستحيل يرجع لافتراضي حقله لا لقيمة مخترعة
/// عند حافة النطاق.
int jsonIntInRange(Object? value, int fallback, int min, int max) {
  final parsed = jsonInt(value);
  if (parsed == null || parsed < min || parsed > max) return fallback;
  return parsed;
}

/// عدد صحيح غير سالب: السالب مستحيل في عدّاد فيرجع صفراً،
/// والنوع الخاطئ [fallback]. بلا حد أعلى: لا سقف مخترع يمس عدّاً
/// سليماً كبيراً.
int jsonNonNegativeInt(Object? value, {int fallback = 0}) {
  final parsed = jsonInt(value);
  if (parsed == null) return fallback;
  return parsed < 0 ? 0 : parsed;
}

/// خريطة JSON إن كانت خريطة فعلاً، وإلا null.
Map<String, dynamic>? jsonMap(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : null;

/// جذر JSON يجب أن يكون خريطة. غير ذلك [FormatException]:
/// فشل تحميل يحفظ الأصل، لا سجل فارغ يدهسه.
Map<String, dynamic> decodeJsonMap(String raw) {
  final decoded = jsonDecode(raw);
  final map = jsonMap(decoded);
  if (map == null) {
    throw const FormatException('جذر JSON المحفوظ ليس خريطة');
  }
  return map;
}

/// جذر JSON يجب أن يكون قائمة. غير ذلك [FormatException] كما أعلاه.
/// عناصر القائمة التالفة تُسقط وحدها عند المستدعي، لا القائمة.
List<dynamic> decodeJsonList(String raw) {
  final decoded = jsonDecode(raw);
  if (decoded is! List) {
    throw const FormatException('جذر JSON المحفوظ ليس قائمة');
  }
  return decoded;
}
