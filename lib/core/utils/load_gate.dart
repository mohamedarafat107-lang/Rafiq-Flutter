import 'package:shared_preferences/shared_preferences.dart';

/// بوابة تحميل البيانات المحفوظة (E6 + شرط عرفات الصريح).
///
/// المشكلة الأصلية: كل Notifier كان يبدأ بحالة فارغة/افتراضية ثم
/// `_load()` غير منتظَر، وكل كتابة تحفظ الحالة كاملة. فعلٌ قبل
/// اكتمال التحميل كان يكتب شبهَ الفارغ فوق المحفوظ كله، وتحميل
/// متأخر كان يدهس فعل المستخدم.
///
/// القواعد هنا صريحة ولا استثناء فيها:
/// 1. لا كتابة قبل تحميل **ناجح**: كل كتابة تنتظر [ready]، وتُحسب
///    من الحالة بعد التحميل لا قبله، فلا يدهس التحميل المتأخر فعلاً
///    ولا يُفقد الفعل.
/// 2. فشل التحميل نفسه (خطأ قراءة، أو جذر محفوظ غير قابل للقراءة)
///    **لا يفتح البوابة**: [ready] ترجع false وتبقى false، فكل كتابة
///    لاحقة في هذه الجلسة تُرفض دون مساس بالحالة أو بالمحفوظ.
///    حالة فارغة أو افتراضية لا تحل أبداً محل بيانات لم نستطع قراءتها.
/// 3. غياب المفتاح (أول تشغيل) تحميل ناجح بحالة ابتدائية، وحقل أو
///    عنصر تالف داخل جذر مقروء يُعالج متسامحاً (tolerant_json.dart)
///    ولا يُعد فشل تحميل.
///
/// ثمن القاعدة الثانية معلَن: جذر تالف فعلاً يجمّد كتابات ذلك القسم
/// حتى مرحلة النسخ/الاسترجاع، بدل محوه صامتاً. الحفظ قبل الراحة.
class LoadGate {
  LoadGate(Future<void> Function() load) {
    _ready = _run(load);
  }

  late final Future<bool> _ready;
  bool _succeeded = false;

  Future<bool> _run(Future<void> Function() load) async {
    try {
      await load();
      _succeeded = true;
      return true;
    } catch (_) {
      // فشل التحميل: البوابة مغلقة نهائياً لهذه الجلسة (القاعدة 2).
      // لا نرمي هنا حتى لا يصير خطأ غير معالَج عند من لا ينتظر.
      return false;
    }
  }

  /// true فقط إن اكتمل التحميل بنجاح. الكتابات تنتظرها وترفض
  /// نفسها عند false.
  Future<bool> get ready => _ready;

  /// هل نجح التحميل واكتمل فعلاً الآن؟ للكتابات المتزامنة التي لا
  /// تستطيع الانتظار (السبحة): قبل النجاح تُرفض لا تُنفَّذ.
  bool get succeeded => _succeeded;
}

/// مصدر shared_preferences قابل للاستبدال في الاختبار فقط
/// (تحميل مؤخر مصطنع أو فاشل). الافتراضي الحقيقي دائماً في التطبيق.
typedef PrefsLoader = Future<SharedPreferences> Function();

Future<SharedPreferences> defaultPrefsLoader() =>
    SharedPreferences.getInstance();

/// نص محفوظ: null عند غياب المفتاح، و[FormatException] إن كان
/// المفتاح حاضراً بنوع غير النص — جذر لا نستطيع قراءته، ففشل
/// تحميل يحفظه لا حالة فارغة تدهسه. (`getString` نفسه يرمي عند
/// نوع خاطئ، لكن صراحة هنا توثّق القرار وتثبّته في الاختبار.)
String? prefsString(SharedPreferences prefs, String key) {
  final value = prefs.get(key);
  if (value == null) return null;
  if (value is String) return value;
  throw FormatException('المفتاح المحفوظ $key ليس نصاً');
}

/// قائمة نصوص محفوظة: null عند الغياب، والعنصر غير النصي يُسقط
/// وحده، ونوع جذر غير القائمة فشل تحميل كما في [prefsString].
List<String>? prefsStringList(SharedPreferences prefs, String key) {
  final value = prefs.get(key);
  if (value == null) return null;
  if (value is List) return value.whereType<String>().toList();
  throw FormatException('المفتاح المحفوظ $key ليس قائمة');
}

/// رقم محفوظ مفرد (حجم خط مثلاً): نوع خاطئ أو غياب = null فيأخذ
/// الحقل افتراضيه. حقل مفرد لا يحمل سجلات أخرى تُفقد، فلا تجميد.
double? prefsDouble(SharedPreferences prefs, String key) {
  final value = prefs.get(key);
  return value is num && value.isFinite ? value.toDouble() : null;
}

/// قيمة منطقية مفردة: نوع خاطئ أو غياب = [fallback].
bool prefsBool(SharedPreferences prefs, String key, bool fallback) {
  final value = prefs.get(key);
  return value is bool ? value : fallback;
}

/// بوابة جاهزة لأي Notifier محفوظ في shared_preferences: يبدأ
/// التحميل مرة واحدة، ويحتفظ بالنسخة التي نجح التحميل منها حتى
/// تكتب الكتابات إليها هي لا إلى مصدر آخر.
mixin LoadGatedPrefs {
  late final LoadGate _gate;
  SharedPreferences? _gatedPrefs;

  /// يُستدعى مرة واحدة من باني الـNotifier. [load] يرمي عند فشل
  /// قراءة أو جذر غير مقروء، فتبقى البوابة مغلقة (انظر [LoadGate]).
  void startGatedLoad(
    PrefsLoader prefsLoader,
    Future<void> Function(SharedPreferences prefs) load,
  ) {
    _gate = LoadGate(() async {
      final prefs = await prefsLoader();
      await load(prefs);
      // لا تُتاح نسخة الكتابة إلا بعد نجاح التحميل كله.
      _gatedPrefs = prefs;
    });
  }

  /// true فقط بعد تحميل ناجح. كل كتابة تنتظرها وترفض نفسها عند
  /// false، وتُحسب من الحالة بعدها لا قبلها.
  Future<bool> get loadReady => _gate.ready;

  /// للكتابات المتزامنة التي لا تستطيع الانتظار.
  bool get loadSucceeded => _gate.succeeded;

  /// نسخة الكتابة — لا تُلمس إلا بعد [loadReady] ناجحة.
  SharedPreferences get gatedPrefs => _gatedPrefs!;
}
