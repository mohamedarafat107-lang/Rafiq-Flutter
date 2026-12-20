import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/storage/protected_record_store.dart';
import '../../core/utils/load_gate.dart';
import '../../shared/models/prayer_time.dart';
import '../prayer/prayer_models.dart';
import '../prayer/prayer_providers.dart';
import 'ramadan_logic.dart';

/// مزوّدات أساس رمضان: ضبط رؤية، ختمة في المخزن المحمي، وإمساكية
/// من مواقيت المستخدم الحقيقية القائمة. لا UI هنا، ولا مكتبات
/// جديدة، ولا مساس بمحرك الأذان أو الويدجت أو أي مفتاح قائم.
///
/// المفاتيح الجديدة كلها في نسخة المستخدم الاحتياطية
/// (`user_backup.dart`): ضبط الرؤية وخانتا الختمة ومؤشرها.

/// مفتاح ضبط الرؤية الجديد. يثبت بعد أول إصدار يصل الهاتف.
const String ramadanOffsetKey = 'ramadan_sighting_offset_v1';

/// جذر سجل الختمة في المخزن المحمي
/// (`.slot_a` / `.slot_b` / `.pointer` مشتقة منه).
const String khatmaRecordKey = 'ramadan_khatma_record';

/// نطاق ضبط الرؤية: الرؤية تختلف عن الحسابي بيوم عادة ويومين في
/// أقصى ما يُحتاط له؛ أوسع من ذلك إدخال خاطئ لا ضبط.
const int ramadanOffsetMin = -2;
const int ramadanOffsetMax = 2;

/// ضبط الرؤية بالأيام، بدلالة `ramadan_logic.dart` الواحدة:
/// الموجب = الشهر أُعلن متأخراً عن الحسابي فتبدأ الشهور متأخرة.
///
/// حقل مفرد صغير لا سجل: غيابه صفر، وقيمة مستحيلة على القرص (نوع
/// خاطئ أو خارج ‎-2..2‎، لا يكتبها التطبيق) لا تُصدَّق ولا تُدهس —
/// صفر في الذاكرة فقط، والقرص كما هو حتى يضبط المستخدم بنفسه.
/// فشل قراءة التخزين نفسه خطأ صريح، ولا كتابة قبله ولا بعده.
class RamadanOffsetNotifier extends AsyncNotifier<int> {
  RamadanOffsetNotifier({PrefsLoader prefsLoader = defaultPrefsLoader})
      : _prefsLoader = prefsLoader;

  final PrefsLoader _prefsLoader;
  SharedPreferences? _prefs;

  @override
  Future<int> build() async {
    _prefs = null;
    final prefs = await _prefsLoader();
    _prefs = prefs;
    final raw = prefs.get(ramadanOffsetKey);
    return raw is int && raw >= ramadanOffsetMin && raw <= ramadanOffsetMax
        ? raw
        : 0;
  }

  /// ضبط بيد المستخدم، مقصور على ‎-2..2‎. ينتظر التحميل أولاً فلا
  /// كتابة قبله، وفشل تحميل يرمي من [future] فلا يكتب شيئاً.
  /// الحالة لا تتقدم إلا بعد قبول المنصة للكتابة.
  Future<void> setOffset(int offset) async {
    await future;
    final clamped = offset.clamp(ramadanOffsetMin, ramadanOffsetMax);
    if (await _prefs!.setInt(ramadanOffsetKey, clamped)) {
      state = AsyncData(clamped);
    }
  }
}

final ramadanOffsetProvider = AsyncNotifierProvider<RamadanOffsetNotifier, int>(
  RamadanOffsetNotifier.new,
);

/// ختمة محفوظة في [ProtectedRecordStore]: خانتا A/B ومؤشر التزام،
/// لا كتابة قبل تحميل ناجح، وفشل تحميل (تلف بلا خانة صالحة أو
/// مخطط أحدث) خطأ صريح في الحالة — **لا ختمة فارغة افتراضية تحل
/// محل تقدم لم نستطع قراءته**. الفارغة وحدها أول تشغيل ثبت فراغه.
///
/// حدّ معلن: بوابة هاتف 2.0.19 (النسخة والاسترجاع على هاتف عرفات)
/// ما زالت مفتوحة؛ هذا الكود محلي مختبر آلياً ولا يُبنى ولا يُرفع
/// قبل إغلاقها واعتماد الحزمة.
class KhatmaNotifier extends AsyncNotifier<KhatmaState> {
  KhatmaNotifier({PrefsLoader prefsLoader = defaultPrefsLoader})
      : _prefsLoader = prefsLoader;

  final PrefsLoader _prefsLoader;
  ProtectedRecordStore? _store;

  /// طابور تعديلات: لمستان سريعتان تُحسبان بالترتيب من الحالة بعد
  /// سابقتهما، فلا تدهس الثانية الأولى بحالة قديمة.
  Future<void> _queue = Future.value();

  @override
  Future<KhatmaState> build() async {
    // مخزن جديد مع كل بناء: إبطال المزوّد (بعد استيراد نسخة مثلاً)
    // يعيد قراءة القرص فعلاً لا ذاكرة جلسة قديمة.
    final store = ProtectedRecordStore(
      recordKey: khatmaRecordKey,
      validate: (data) => KhatmaState.fromJson(data) != null,
      prefsLoader: _prefsLoader,
    );
    _store = store;
    final record = await store.load(); // يرمي عند فشل صريح.
    if (record == null) return const KhatmaState();
    // تحقق المخزن مرّ بهذا الفكّ نفسه، فلا null هنا إلا بتناقض كود.
    return KhatmaState.fromJson(record.data) ??
        (throw StateError('سجل ختمة اجتاز التحقق ولم يُفكّ'));
  }

  Future<void> _mutate(KhatmaState Function(KhatmaState) change) {
    final result = _queue.then((_) async {
      // ينتظر التحميل ويرمي عند فشله: صفر كتابات في الحالين.
      final current = state.valueOrNull ?? await future;
      final next = change(current);
      if (next == current) return;
      await _store!.save(next.toJson());
      // لا تتقدم الحالة إلا بعد التزام الحفظ فعلاً.
      state = AsyncData(next);
    });
    _queue = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  /// تعليم جزء 1..30 أو إلغاؤه، بلا عقاب ولا تأكيد مرعب.
  Future<void> toggleJuz(int juz) => _mutate((s) => s.toggleJuz(juz));

  /// أين يقف الآن، أو null لمسح الموضع. خارج 1..30 يُعامل كمسح.
  Future<void> setCurrentJuz(int? juz) => _mutate((s) => s.withCurrentJuz(juz));
}

final khatmaProvider = AsyncNotifierProvider<KhatmaNotifier, KhatmaState>(
  KhatmaNotifier.new,
);

/// إمساكية رمضان المقصود: أيام حقيقية فقط، وحالة صادقة عند النقص.
///
/// [days] لا تحمل يوماً تجريبياً أبداً ولو كان [isDemo] — التجريبي
/// في خدمة المواقيت يوم واحد موسوم عند غياب الشبكة والكاش، وعرضه
/// في جدول شهر كأنه مواقيت إفطار كذب. الناقص يُقال ناقصاً في
/// [failureLabel] بدل ملئه، و[isComplete] هي حارس الواجهة.
class RamadanImsakia {
  const RamadanImsakia({
    required this.days,
    required this.isDemo,
    required this.failureLabel,
    required this.startDate,
    required this.monthLength,
  });

  /// أيام رمضان الحقيقية المتاحة مرتبة، قد تنقص عن الشهر عند فشل
  /// شهر ميلادي من الشهرين، وقد تكون فارغة.
  final List<DayPrayers> days;

  /// true إن كان ما رجع من الخدمة تجريبياً (لا شبكة ولا كاش) لشهر
  /// لازم واحد على الأقل. [days] مع ذلك حقيقية وحدها أو فارغة.
  final bool isDemo;

  /// سبب عربي واضح للنقص أو الغياب، أو null عند اكتمال الشهر.
  final String? failureLabel;

  final DateTime startDate;
  final int monthLength;

  bool get isComplete => days.length == monthLength;

  /// يوم رمضان 1..[monthLength] لتاريخ يوم في [days]، أو null.
  int? ramadanDayOf(DateTime date) {
    final diff = DateTime.utc(date.year, date.month, date.day)
        .difference(
            DateTime.utc(startDate.year, startDate.month, startDate.day))
        .inDays;
    return diff >= 0 && diff < monthLength ? diff + 1 : null;
  }
}

/// تجميع الإمساكية من شهور ميلادية مجلوبة — خالص قابل للاختبار
/// بلا شبكة. يُبقي أيام رمضان الحقيقية السليمة وحدها (فجر ومغرب
/// حاضرين على الأقل، بلا تكرار تاريخ)، ويعلن النقص وسببه.
RamadanImsakia assembleImsakia(
  RamadanStatus status,
  List<PrayerDaysData> months,
) {
  final start = status.startDate;
  final end = status.endDate;
  final byDate = <DateTime, DayPrayers>{};
  var sawDemo = false;
  PrayerFetchFailure? failure;
  for (final month in months) {
    if (month.source == PrayerTimesSource.demo) sawDemo = true;
    failure ??= month.failure;
    for (final day in month.days) {
      if (day.isDemo) {
        sawDemo = true;
        continue; // تجريبي لا يدخل جدول إفطار أبداً.
      }
      final date = DateTime(day.date.year, day.date.month, day.date.day);
      if (date.isBefore(start) || date.isAfter(end)) continue;
      if (day.prayerOf(PrayerKey.fajr) == null ||
          day.prayerOf(PrayerKey.maghrib) == null) {
        continue; // يوم ناقص الفجر أو المغرب لا يصلح إمساكية.
      }
      byDate.putIfAbsent(date, () => day);
    }
  }
  final days = byDate.values.toList()..sort((a, b) => a.date.compareTo(b.date));
  final complete = days.length == status.monthLength;
  return RamadanImsakia(
    days: List.unmodifiable(days),
    isDemo: sawDemo,
    failureLabel: complete
        ? null
        : days.isEmpty
            ? failure == PrayerFetchFailure.noConnection
                ? 'الإمساكية تحتاج مواقيت موقعك الحقيقية، ولا اتصال '
                    'ولا مواقيت محفوظة لهذه الأيام بعد. افتح التطبيق '
                    'مرة بنت وستُحفظ.'
                : 'تعذر جلب مواقيت رمضان الحقيقية الآن، فلا جدول '
                    'مخترعاً بدلها. حاول مرة أخرى لاحقاً.'
            : 'المتاح الآن ${days.length} من ${status.monthLength} '
                'يوماً بمواقيت حقيقية؛ الباقي لم يصل بعد ولم يُملأ '
                'بتقدير.',
    startDate: start,
    monthLength: status.monthLength,
  );
}

/// إمساكية رمضان المقصود (القادم أو الحالي) بموقع المستخدم
/// وطريقته وفروقه من إعداداته القائمة، عبر خدمة المواقيت القائمة
/// نفسها: كاش الشهر المكتمل أولاً بلا شبكة، وإلا جلبها القائم
/// (وكاشه عند فشلها، وتجريبيها الموسوم الذي تسقطه [assembleImsakia]).
/// شهران ميلاديان على الأكثر عملياً، بالتسلسل لا بدفعة طلبات.
///
/// لا جدولة إشعارات من هنا أبداً: تنبيهات رمضان تدخل محرك E2
/// ببطاقتها، وهذه قراءة عرض فقط. إفطار = مغرب الموقع المحسوب،
/// و«إمساك» ليس وقتاً فلكياً مستقلاً في البيانات — الفجر هو الحدّ.
final imsakiaProvider = FutureProvider<RamadanImsakia>((ref) async {
  final settings = await ref.watch(prayerSettingsProvider.future);
  final offset = await ref.watch(ramadanOffsetProvider.future);
  final service = ref.watch(prayerTimesServiceProvider);
  final status = ramadanStatus(DateTime.now(), offsetDays: offset);

  final months = <PrayerDaysData>[];
  var cursor = DateTime(status.startDate.year, status.startDate.month);
  final last = DateTime(status.endDate.year, status.endDate.month);
  while (!cursor.isAfter(last)) {
    months.add(
      await service.cachedMonth(settings, cursor.year, cursor.month) ??
          await service.fetchMonth(settings, cursor.year, cursor.month),
    );
    cursor = DateTime(cursor.year, cursor.month + 1);
  }
  return assembleImsakia(status, months);
});
