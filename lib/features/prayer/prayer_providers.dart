import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/notifications/notification_service.dart';
import '../../core/notifications/widget_service.dart';
import '../../core/services/prayer_times_service.dart';
import '../../core/utils/load_gate.dart';
import '../../core/utils/tolerant_json.dart';
import '../../shared/models/prayer_time.dart';
import '../azkar/azkar_providers.dart';
import 'prayer_logic.dart';
import 'prayer_models.dart';

/// مزوّدات المرحلة السادسة: إعدادات محفوظة، مواقيت أيام قادمة وشهر،
/// ومزامنة الإشعارات والويدجت عند فتح التطبيق وكل تغيير إعدادات/موقع.

final prayerTimesServiceProvider = Provider<PrayerTimesService>(
  (ref) => PrayerTimesService(),
);

// المفتاح الأصلي كما هو منذ المرحلة السادسة، بلا تغيير ولا ترحيل.
const String _settingsKey = 'prayer_settings_v1';

/// E11 — نسخة أخيرة صالحة للإعدادات وحدها (حد أدنى مقرر في بطاقة
/// المرحلة؛ النسخ الشامل مرحلته لاحقاً ولا يُبتلع هنا). مفتاح جديد
/// مضاف، لا تغيير في أي مفتاح قائم.
const String _settingsShadowKey = 'prayer_settings_v1_shadow';

class PrayerSettingsNotifier extends AsyncNotifier<PrayerSettings> {
  PrayerSettingsNotifier({PrefsLoader prefsLoader = defaultPrefsLoader})
      : _prefsLoader = prefsLoader;

  final PrefsLoader _prefsLoader;

  /// شرط عرفات: لا كتابة قبل تحميل ناجح. فشل القراءة، أو أصل وظل
  /// غير مقروءين، يبقي هذا false فلا يُكتب افتراضي فوق محفوظ لم
  /// يُقرأ. الافتراضي عندها للعرض في الذاكرة فقط كما كان، والأصل
  /// والظل على القرص كما هما بتاتاً.
  bool _loadSucceeded = false;
  SharedPreferences? _prefs;

  /// قراءة نسخة واحدة: غائبة، أو مقروءة (حقولها متسامحة حقلاً
  /// حقلاً في النموذج)، أو حاضرة بجذر غير مقروء.
  ({bool present, PrayerSettings? settings}) _read(
    SharedPreferences prefs,
    String key,
  ) {
    if (prefs.get(key) == null) return (present: false, settings: null);
    try {
      return (
        present: true,
        settings:
            PrayerSettings.fromJson(decodeJsonMap(prefsString(prefs, key)!)),
      );
    } catch (_) {
      return (present: true, settings: null);
    }
  }

  @override
  Future<PrayerSettings> build() async {
    _loadSucceeded = false;
    _prefs = null;
    final SharedPreferences prefs;
    try {
      prefs = await _prefsLoader();
    } catch (_) {
      // فشل قراءة نفسه: عرض افتراضي في الذاكرة، وبوابة كتابة مغلقة.
      return const PrayerSettings();
    }
    _prefs = prefs;
    final primary = _read(prefs, _settingsKey);
    if (primary.settings != null) {
      _loadSucceeded = true;
      return primary.settings!;
    }
    final shadow = _read(prefs, _settingsShadowKey);
    if (shadow.settings != null) {
      // أصل تالف أو مفقود وظل صالح: آخر نسخة صالحة محفوظة هي
      // الإعدادات، لا القاهرة الافتراضية. التحميل لا يكتب شيئاً؛
      // الأصل يُشفى عند أول حفظ ناجح من المستخدم.
      _loadSucceeded = true;
      return shadow.settings!;
    }
    if (!primary.present && !shadow.present) {
      // أول تشغيل فعلاً: لا شيء محفوظاً يُدهس.
      _loadSucceeded = true;
    }
    // حاضر غير مقروء في النسختين أو إحداهما بلا بديل صالح: فشل
    // تحميل، كتابة مرفوضة، والمحفوظ كما هو حتى مرحلة الاسترجاع.
    return const PrayerSettings();
  }

  Future<void> saveSettings(PrayerSettings settings) async {
    if (!_loadSucceeded) return;
    state = AsyncData(settings);
    try {
      final raw = jsonEncode(settings.toJson());
      // الظل يُكتب مع كل حفظ ناجح وبنفس النص بتاتاً، وبعد نجاح
      // الأصل فقط: ظل أحدث من أصل فاشل كان سيكذب عند الاسترجاع.
      if (await _prefs!.setString(_settingsKey, raw)) {
        await _prefs!.setString(_settingsShadowKey, raw);
      }
    } catch (_) {
      // الحفظ فشل لكن الحالة الحالية تعمل لهذه الجلسة.
    }
  }

  /// تحديد الموقع بـGPS الآن وحفظه مصدراً للمواقيت.
  /// يرجع رسالة عربية عند أي تعذر، أو null عند النجاح.
  Future<String?> useGpsLocation() async {
    final current = state.valueOrNull ?? const PrayerSettings();
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return 'خدمة الموقع مغلقة في الهاتف. فعّلها من الإعدادات أو اختر محافظتك يدوياً.';
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        return 'لم يُمنح إذن الموقع. يمكنك اختيار محافظتك يدوياً، أو منح الإذن والمحاولة مجدداً.';
      }
      if (permission == LocationPermission.deniedForever) {
        return 'إذن الموقع مرفوض نهائياً. فعّله من إعدادات التطبيق في الهاتف، أو اختر محافظتك يدوياً.';
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );
      await saveSettings(
        current.copyWith(
          locationMode: LocationMode.gps,
          gpsLatitude: position.latitude,
          gpsLongitude: position.longitude,
          gpsLabel: 'موقعي الحالي',
        ),
      );
      return null;
    } catch (_) {
      return 'تعذر تحديد الموقع الآن. تحقق من GPS وحاول مجدداً، أو اختر محافظتك يدوياً.';
    }
  }

  /// تحديث صامت لإحداثيات GPS عند فتح شاشة الصلاة إن كان الإذن ممنوحاً
  /// أصلاً وتحرّك المستخدم مسافة مؤثرة — دون أي طلب إذن مفاجئ.
  Future<void> refreshGpsIfNeeded() async {
    final current = state.valueOrNull;
    if (current == null ||
        current.locationMode != LocationMode.gps ||
        !current.hasGpsLocation) {
      return;
    }
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return;
      final permission = await Geolocator.checkPermission();
      if (permission != LocationPermission.always &&
          permission != LocationPermission.whileInUse) {
        return;
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 10),
        ),
      );
      final movedLatitude =
          (position.latitude - current.gpsLatitude!).abs() > 0.02;
      final movedLongitude =
          (position.longitude - current.gpsLongitude!).abs() > 0.02;
      if (movedLatitude || movedLongitude) {
        await saveSettings(
          current.copyWith(
            gpsLatitude: position.latitude,
            gpsLongitude: position.longitude,
          ),
        );
      }
    } catch (_) {
      // الإحداثيات المحفوظة تظل صالحة.
    }
  }
}

final prayerSettingsProvider =
    AsyncNotifierProvider<PrayerSettingsNotifier, PrayerSettings>(
  PrayerSettingsNotifier.new,
);

/// E4 — كاش أولاً ثم تحديث خلفي، بقاعدة واحدة للمواقيت كلها:
/// محفوظ صالح كامل التغطية يُعرض فوراً بلا انتظار شبكة، والتحديث
/// القائم نفسه (شبكة، بديل E5 اليومي، فشل للمحفوظ الموسوم) يعمل
/// خلفه ويحل محله إن رجع ببيانات فعلية. تجريبي لا يُنزّل محفوظاً
/// صالحاً أبداً، وفشل غير متوقع يُبقي المعروض كما هو، وجيل كل بناء
/// يُسقط تحديث إعدادات أو تحديثاً يدوياً سبقه بناء أحدث فلا يفوز
/// قديم. بلا كاش صالح: طريق الشبكة القائم وحده، بمهلاته ووسومه.
/// البيانات المحدَّثة تصل الإشعارات والويدجت من مراقبة المزامنة
/// القائمة لهذا المزوّد نفسه — لا مسار أذان جديد ولا لمس لمحركها،
/// ومزامنة ثانية ببيانات محدَّثة آمنة التكرار بحارس أجيال E2.
class _CacheFirstPrayer {
  int _generation = 0;

  Future<PrayerDaysData> run({
    required Future<PrayerDaysData?> Function() cached,
    required Future<PrayerDaysData> Function() refresh,
    required void Function(PrayerDaysData fresh) apply,
  }) async {
    final generation = ++_generation;
    final saved = await cached();
    if (saved == null) return refresh();
    unawaited(_refreshBehind(generation, refresh, apply));
    return saved;
  }

  Future<void> _refreshBehind(
    int generation,
    Future<PrayerDaysData> Function() refresh,
    void Function(PrayerDaysData fresh) apply,
  ) async {
    try {
      final fresh = await refresh();
      if (generation != _generation) return;
      // E5 ممتدة للعرض: فشل تحديث خلفي لا يستبدل محفوظاً صالحاً
      // معروضاً بتجريبي. محفوظ بسبب فشله الصريح يُقبل، فالوسم
      // يصير صادقاً («محفوظة، لا اتصال») والبيانات هي نفسها.
      if (fresh.source == PrayerTimesSource.demo) return;
      apply(fresh);
    } catch (_) {
      // المعروض المحفوظ يبقى؛ لا خطأ يدهس مواقيت صالحة.
    }
  }
}

class PrayerDaysNotifier extends AsyncNotifier<PrayerDaysData> {
  final _cacheFirst = _CacheFirstPrayer();
  @override
  Future<PrayerDaysData> build() async {
    final settings = await ref.watch(prayerSettingsProvider.future);
    final service = ref.watch(prayerTimesServiceProvider);
    return _cacheFirst.run(
      cached: () => service.cachedUpcomingDays(settings),
      refresh: () => service.fetchUpcomingDays(settings),
      apply: (fresh) => state = AsyncData(fresh),
    );
  }
}

/// مواقيت اليوم + 14 يوماً قادماً بإعدادات المستخدم الحالية.
final prayerDaysProvider =
    AsyncNotifierProvider<PrayerDaysNotifier, PrayerDaysData>(
  PrayerDaysNotifier.new,
);

class PrayerMonthNotifier
    extends FamilyAsyncNotifier<PrayerDaysData, ({int year, int month})> {
  final _cacheFirst = _CacheFirstPrayer();
  @override
  Future<PrayerDaysData> build(({int year, int month}) month) async {
    final settings = await ref.watch(prayerSettingsProvider.future);
    final service = ref.watch(prayerTimesServiceProvider);
    return _cacheFirst.run(
      cached: () => service.cachedMonth(settings, month.year, month.month),
      refresh: () => service.fetchMonth(settings, month.year, month.month),
      apply: (fresh) => state = AsyncData(fresh),
    );
  }
}

/// مواقيت شهر محدد لتقويم الشهر والتنقل بين الأيام.
final prayerMonthProvider = AsyncNotifierProvider.family<PrayerMonthNotifier,
    PrayerDaysData, ({int year, int month})>(PrayerMonthNotifier.new);

/// نتيجة آخر مزامنة إشعارات/ويدجت لعرضها بصدق في الإعدادات.
class PrayerSyncResult {
  const PrayerSyncResult({
    required this.scheduledCount,
    required this.exactScheduling,
    required this.skippedDemoData,
    required this.notificationsPermitted,
    this.stoppedByUser = false,
    this.incomplete = false,
    this.missingCount = 0,
    this.failure,
  });

  final int scheduledCount;

  /// false يعني أن النظام لم يمنح الجدولة الدقيقة فالإشعارات تقريبية.
  final bool exactScheduling;

  /// true عند بيانات تجريبية: لا أذان يُجدول من مواقيت غير فعلية،
  /// ولا يُلغى أي جدول صالح سابق ولا تُمس الويدجت (E5).
  final bool skippedDemoData;

  /// سبب فشل التحديث عند التجريبي/المحفوظ، لرسالة صادقة في الإعدادات.
  final PrayerFetchFailure? failure;

  /// E7: إذن إشعارات النظام الفعلي وقت المزامنة. بدونه المنبهات
  /// مجدولة لكن محجوبة عند العرض، فلا يجوز ادعاء «مجدول».
  final bool notificationsPermitted;

  /// E7: المستخدم عطّل كل شيء صراحة — ليست فشلاً ولا إذناً مفقوداً.
  final bool stoppedByUser;

  /// E7: مزامنة E2 لم تثبت كل المستهدفات، و[missingCount] عدد الناقص.
  final bool incomplete;
  final int missingCount;
}

/// E8: آخر إذن إشعارات قُرئ عند استئناف، لعرض صادق في البطاقة دون
/// إعادة جدولة لا لزوم لها (المنبهات قائمة والحجب عند العرض).
/// null = لم يحدث استئناف بعد، فتُستخدم حالة نتيجة المزامنة.
final notificationPermissionDisplayProvider = StateProvider<bool?>(
  (ref) => null,
);

/// مزامنة الإشعارات والويدجت: تعمل عند فتح التطبيق (تُراقب من الهيكل)
/// وتُعاد تلقائياً عند تغيير إعدادات الصلاة أو الأذكار أو المواقيت.
final prayerSyncProvider = FutureProvider<PrayerSyncResult>((ref) async {
  // حارس جيل الويدجت: يُخصَّص قبل أي انتظار، فمزامنة بدأت لاحقاً
  // أكبر جيلاً دائماً ولا تكتب أقدم فوقها ولا تختلط مفاتيحهما.
  final widgetGeneration = PrayerWidgetService.instance.nextGeneration();
  final settings = await ref.watch(prayerSettingsProvider.future);
  final daysData = await ref.watch(prayerDaysProvider.future);
  final azkar = ref.watch(azkarRemindersProvider);
  final now = DateTime.now();

  // E7: فحص إذن فعلي رخيص مع كل مزامنة، قراءة حالة فقط لا جدولة.
  final notificationsPermitted =
      await NotificationService.instance.areNotificationsEnabled();
  final action = prayerSyncAction(
    source: daysData.source,
    notificationsEnabled: settings.notificationsEnabled,
    azkarMorningEnabled: azkar.morningEnabled,
    azkarEveningEnabled: azkar.eveningEnabled,
  );

  if (action == PrayerSyncAction.keepExisting) {
    // E5، القاعدة التي ضربتنا فعلياً في 17 ديسمبر 2026: فشل جلب أو
    // بيانات تجريبية لا يلمس الإشعارات ولا الويدجت أبداً. آخر جدول
    // صالح مجدول (أذاناً وأذكاراً) يبقى شغالاً، والويدجت تبقى على آخر
    // مواقيت صالحة عندها، والواجهة وحدها تقول إن التحديث فشل ولماذا.
    return PrayerSyncResult(
      scheduledCount: 0,
      exactScheduling: false,
      skippedDemoData: true,
      notificationsPermitted: notificationsPermitted,
      failure: daysData.failure,
    );
  }

  if (action == PrayerSyncAction.cancelAllExplicitly) {
    // تعطيل المستخدم الصريح لكل شيء هو الطريق الوحيد للإلغاء الكلي.
    // الويدجت ليست إشعاراً: تُحدَّث بالمواقيت الفعلية إن وُجدت، ولا
    // تُمس إطلاقاً عند بيانات تجريبية.
    await NotificationService.instance.cancelAll();
    if (daysData.source != PrayerTimesSource.demo) {
      await PrayerWidgetService.instance.update(
        buildWidgetData(days: daysData.days, now: now),
        generation: widgetGeneration,
      );
    }
    return PrayerSyncResult(
      scheduledCount: 0,
      exactScheduling: false,
      skippedDemoData: daysData.source == PrayerTimesSource.demo,
      notificationsPermitted: notificationsPermitted,
      stoppedByUser: true,
      failure: daysData.failure,
    );
  }

  final plan = buildNotificationPlan(
    days: daysData.days,
    settings: settings,
    azkar: AzkarReminderPlan(
      morningEnabled: azkar.morningEnabled,
      morningHour: azkar.morningHour,
      morningMinute: azkar.morningMinute,
      eveningEnabled: azkar.eveningEnabled,
      eveningHour: azkar.eveningHour,
      eveningMinute: azkar.eveningMinute,
    ),
    now: now,
  );
  // E8: تجاوز DND الفعلي = اختيار المستخدم وسياسة ممنوحة معاً.
  // بلا سياسة نجدول بالقناة العادية فلا ادعاء تجاوز، والقناة تُبنى
  // بعد ثبوت المنح مرة واحدة لكل انتقال، لا قبله كما كان.
  var effectiveBypass = false;
  if (settings.bypassDoNotDisturb) {
    final service = NotificationService.instance;
    effectiveBypass = await service.hasNotificationPolicyAccess();
    if (effectiveBypass) {
      await service.ensureDndChannelReady();
    } else {
      await service.markDndChannelNotReady();
    }
  }
  final result = await NotificationService.instance.schedulePlan(
    plan,
    bypassDoNotDisturb: effectiveBypass,
  );
  await PrayerWidgetService.instance.update(
    buildWidgetData(days: daysData.days, now: now),
    generation: widgetGeneration,
  );
  return PrayerSyncResult(
    scheduledCount: result.scheduled,
    exactScheduling: result.exact,
    skippedDemoData: false,
    notificationsPermitted: notificationsPermitted,
    incomplete: result.incomplete,
    missingCount: result.missingCount,
    failure: daysData.failure,
  );
});
