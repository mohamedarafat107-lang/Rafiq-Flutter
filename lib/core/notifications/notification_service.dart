import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../features/prayer/prayer_logic.dart';
import '../../features/prayer/prayer_models.dart';
import 'notification_sync.dart';

/// خدمة إشعارات الأذان والتنبيهات (المرحلة السادسة) فوق
/// flutter_local_notifications + timezone.
///
/// حدود أندرويد بصراحة (تظهر للمستخدم أيضاً في الواجهة):
/// - على أندرويد 8+ صوت الإشعار وأهميته مرتبطان بقناة الإشعار ويُثبَّتان
///   عند إنشاء القناة؛ لذلك لكل صوت قناة مستقلة، وتغيير صوت صلاة يعني
///   نقلها لقناة أخرى لا تعديل قناة قائمة.
/// - مستوى الصوت و«عدم الإزعاج» بيد النظام وإعدادات القناة في إعدادات
///   الهاتف، لا بيد التطبيق. قناة الأذان تستخدم مجرى «المنبه» حتى يتبع
///   مستوى صوت المنبه، وتجاوز عدم الإزعاج اختياري ويحتاج إذناً خاصاً.
/// - الجدولة الدقيقة تحتاج إذن SCHEDULE_EXACT_ALARM (أندرويد 12+)؛ بدونه
///   نجدول بتقريب allowWhileIdle وقد يتأخر الإشعار دقائق، ونخبر المستخدم.
/// - موفّرات البطارية في بعض الهواتف قد تقتل التطبيق وتؤخر الإشعارات؛
///   الإرشاد في الواجهة: استثناء رفيق من تحسين البطارية.
class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;

  // قنوات الإشعار: الصوت يُثبَّت عند الإنشاء، فكل صوت له قناته.
  static const String adhanChannelId = 'rafiq_adhan_v1';

  /// E8 تكميلي: معرّف جديد عمداً. قناة v1 أُنشئت في نسخ سابقة عند كل
  /// تهيئة قبل منح سياسة DND، وأندرويد رسمياً يستعيد القناة المحذوفة
  /// بإعداداتها القديمة إن أُعيد إنشاؤها بنفس المعرّف، فحذفها وإعادة
  /// بنائها لا يضمنان bypassDnd. قناة v2 لا تُنشأ إلا بعد ثبوت المنح،
  /// فتولد بالتجاوز من أول إنشاء.
  static const String adhanDndChannelId = 'rafiq_adhan_dnd_v2';
  static const String _legacyDndChannelId = 'rafiq_adhan_dnd_v1';
  static const String alertChannelId = 'rafiq_alert_v1';
  static const String silentChannelId = 'rafiq_silent_v1';
  static const String remindersChannelId = 'rafiq_reminders_v1';

  /// اسم ملف الأذان في android/app/src/main/res/raw (بدون امتداد).
  static const String adhanRawResource = 'adhan_haram';

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  Future<void> initialize() async {
    if (_initialized) return;
    tz_data.initializeTimeZones();
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@drawable/ic_stat_rafiq'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    );
    await _plugin.initialize(settings: settings);
    await _createChannels();
    _initialized = true;
  }

  Future<void> _createChannels() async {
    final android = _android;
    if (android == null) return;
    const adhanSound = RawResourceAndroidNotificationSound(adhanRawResource);
    await android.createNotificationChannel(
      const AndroidNotificationChannel(
        adhanChannelId,
        'أذان الصلاة',
        description: 'أذان كامل بصوت الحرم عند دخول وقت الصلاة',
        importance: Importance.max,
        playSound: true,
        sound: adhanSound,
        audioAttributesUsage: AudioAttributesUsage.alarm,
        enableVibration: true,
      ),
    );
    // قناة تجاوز DND لا تُنشأ هنا أبداً (E8): إنشاؤها قبل منح السياسة
    // يثبّتها بلا تجاوز، وتُنشأ في ensureDndChannelReady بعد المنح فقط.
    await android.createNotificationChannel(
      const AndroidNotificationChannel(
        alertChannelId,
        'تنبيهات الصلاة',
        description: 'تنبيه قصير قبل الصلاة وعند الإقامة وللشروق',
        importance: Importance.high,
        playSound: true,
        enableVibration: true,
      ),
    );
    await android.createNotificationChannel(
      const AndroidNotificationChannel(
        silentChannelId,
        'إشعارات صلاة صامتة',
        description: 'إشعار يظهر دون صوت لمن اختار الصامت',
        importance: Importance.defaultImportance,
        playSound: false,
        enableVibration: false,
      ),
    );
    await android.createNotificationChannel(
      const AndroidNotificationChannel(
        remindersChannelId,
        'تذكيرات الأذكار',
        description: 'تذكير أذكار الصباح والمساء',
        importance: Importance.defaultImportance,
        playSound: true,
        enableVibration: false,
      ),
    );
  }

  // ------------------------------------------------------------- الصلاحيات
  /// هل إشعارات التطبيق مفعّلة في النظام؟ (أندرويد 13+ تحتاج إذناً)
  Future<bool> areNotificationsEnabled() async {
    await initialize();
    return await _android?.areNotificationsEnabled() ?? false;
  }

  Future<bool> requestNotificationsPermission() async {
    await initialize();
    return await _android?.requestNotificationsPermission() ?? false;
  }

  /// هل يسمح النظام بجدولة دقيقة على وقت الصلاة تماماً؟
  Future<bool> canScheduleExact() async {
    await initialize();
    return await _android?.canScheduleExactNotifications() ?? false;
  }

  /// يفتح صفحة إعدادات النظام الخاصة بالمنبهات الدقيقة.
  Future<bool> requestExactAlarmsPermission() async {
    await initialize();
    return await _android?.requestExactAlarmsPermission() ?? false;
  }

  /// يفتح إعدادات «عدم الإزعاج» للسماح لقناة الأذان بتجاوزه.
  /// يجب استدعاؤها قبل إنشاء قناة bypassDnd حتى لا يتجاهلها النظام؛
  /// لذلك قناة v2 لا تُنشأ إلا بعد منح الإذن في
  /// [recreateDndChannel].
  Future<void> requestNotificationPolicyAccess() async {
    await initialize();
    await _android?.requestNotificationPolicyAccess();
  }

  /// E8: هل إذن سياسة «عدم الإزعاج» ممنوح فعلاً الآن؟ واجهة الحزمة
  /// المثبتة نفسها (منذ 19.2، والمشروع على 20.x) — لا قناة أصلية
  /// ولا مكتبة جديدة.
  Future<bool> hasNotificationPolicyAccess() async {
    await initialize();
    return await _android?.hasNotificationPolicyAccess() ?? false;
  }

  static const _dndChannelReadyKey = 'dnd_channel_built_with_policy_v2';

  /// E8: قناة التجاوز تُبنى فقط بعد ثبوت منح السياسة، ومرة واحدة لكل
  /// انتقال منح (علم دائم). إعادة البناء تمسح تخصيص المستخدم للقناة
  /// في إعدادات الهاتف، فلا تحدث عند كل مزامنة. العلم الغائب عند أول
  /// تحديث يصلح أيضاً قناة بُنيت قبل المنح في نسخة سابقة، مرة واحدة.
  Future<void> ensureDndChannelReady() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_dndChannelReadyKey) ?? false) return;
    await recreateDndChannel();
    await prefs.setBool(_dndChannelReadyKey, true);
  }

  /// سُحبت السياسة: المنح التالي انتقال جديد يستحق بناء قناة بعده.
  Future<void> markDndChannelNotReady() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_dndChannelReadyKey, false);
  }

  /// E8: لقطة الأذونات الثلاثة لفحص الاستئناف. قراءات نظام رخيصة،
  /// لا شبكة ولا جدولة.
  Future<NotificationPermissionState> permissionState() async =>
      NotificationPermissionState(
        notifications: await areNotificationsEnabled(),
        exactAlarms: await canScheduleExact(),
        dndPolicy: await hasNotificationPolicyAccess(),
      );

  Future<void> recreateDndChannel() async {
    await initialize();
    final android = _android;
    if (android == null) return;
    // حذف يتيمة v1 فقط حتى لا تربك إعدادات الهاتف؛ v2 لا تُحذف أبداً
    // لأن إعادة إنشاء نفس المعرّف تستعيد إعدادات قديمة. إنشاء موجودة
    // أصلاً آمن: أندرويد يحدّث الاسم والوصف ويبقي سلوكها وتخصيصها.
    await android.deleteNotificationChannel(channelId: _legacyDndChannelId);
    await android.createNotificationChannel(
      const AndroidNotificationChannel(
        adhanDndChannelId,
        'أذان الصلاة (تجاوز عدم الإزعاج)',
        description: 'أذان كامل يتجاوز وضع عدم الإزعاج إن سمح النظام',
        importance: Importance.max,
        playSound: true,
        sound: RawResourceAndroidNotificationSound(adhanRawResource),
        audioAttributesUsage: AudioAttributesUsage.alarm,
        enableVibration: true,
        bypassDnd: true,
      ),
    );
  }

  // --------------------------------------------------------------- الجدولة
  AndroidNotificationDetails _detailsFor(
    PlannedNotification item, {
    required bool bypassDoNotDisturb,
  }) {
    switch (item.kind) {
      case PlannedNotificationKind.azkarMorning:
      case PlannedNotificationKind.azkarEvening:
        return const AndroidNotificationDetails(
          remindersChannelId,
          'تذكيرات الأذكار',
          channelDescription: 'تذكير أذكار الصباح والمساء',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          icon: '@drawable/ic_stat_rafiq',
        );
      case PlannedNotificationKind.preAlert:
      case PlannedNotificationKind.iqama:
        return const AndroidNotificationDetails(
          alertChannelId,
          'تنبيهات الصلاة',
          channelDescription: 'تنبيه قصير قبل الصلاة وعند الإقامة وللشروق',
          importance: Importance.high,
          priority: Priority.high,
          icon: '@drawable/ic_stat_rafiq',
        );
      case PlannedNotificationKind.prayerTime:
        switch (item.sound) {
          case AdhanSound.fullAdhan:
            return AndroidNotificationDetails(
              bypassDoNotDisturb ? adhanDndChannelId : adhanChannelId,
              bypassDoNotDisturb
                  ? 'أذان الصلاة (تجاوز عدم الإزعاج)'
                  : 'أذان الصلاة',
              channelDescription: 'أذان كامل بصوت الحرم عند دخول وقت الصلاة',
              importance: Importance.max,
              priority: Priority.max,
              icon: '@drawable/ic_stat_rafiq',
              playSound: true,
              sound: const RawResourceAndroidNotificationSound(
                adhanRawResource,
              ),
              audioAttributesUsage: AudioAttributesUsage.alarm,
              category: AndroidNotificationCategory.alarm,
              visibility: NotificationVisibility.public,
              channelBypassDnd: bypassDoNotDisturb,
            );
          case AdhanSound.shortAlert:
            return const AndroidNotificationDetails(
              alertChannelId,
              'تنبيهات الصلاة',
              channelDescription: 'تنبيه قصير قبل الصلاة وعند الإقامة وللشروق',
              importance: Importance.high,
              priority: Priority.high,
              icon: '@drawable/ic_stat_rafiq',
            );
          case AdhanSound.silent:
            return const AndroidNotificationDetails(
              silentChannelId,
              'إشعارات صلاة صامتة',
              channelDescription: 'إشعار يظهر دون صوت لمن اختار الصامت',
              importance: Importance.defaultImportance,
              priority: Priority.defaultPriority,
              icon: '@drawable/ic_stat_rafiq',
              playSound: false,
              enableVibration: false,
            );
        }
    }
  }

  /// محرك E2: قفل وجيل وحالة دائمة وتحقق من المعلقة قبل إلغاء الزائد.
  /// الحالة في مفتاح إضافي جديد فقط؛ مفاتيح بيانات المستخدم لا تُمسّ.
  late final NotificationSyncEngine _engine = NotificationSyncEngine(
    backend: _PluginBackend(this),
    store: _PreferencesSyncStore(),
  );

  /// مزامنة خطة جديدة بأمان (E2): جدولة الجديد، تحقق فعلي من
  /// المعلقة، ثم إلغاء الزائد فقط — لا إلغاء كلٍّ قبل الجدولة أبداً.
  /// [scheduled] عدد المستهدفات المثبتة في النظام بعد التحقق.
  /// E7: حالة اكتمال E2 وعدد الناقص يُمرَّران للواجهة بدل إسقاطهما،
  /// فالفشل الجزئي لا يُعرض نجاحاً. أي حالة غير complete ناقصة بصدق.
  Future<({int scheduled, bool exact, bool incomplete, int missingCount})>
  schedulePlan(
    List<PlannedNotification> plan, {
    required bool bypassDoNotDisturb,
  }) async {
    await initialize();
    final outcome = await _engine.sync(
      plan,
      bypassDoNotDisturb: bypassDoNotDisturb,
    );
    return (
      scheduled: outcome.scheduled,
      exact: outcome.exact,
      incomplete: outcome.status != NotificationSyncStatus.complete,
      missingCount: outcome.missingIds.length,
    );
  }

  /// إلغاء مجدولنا كله عبر المحرك نفسه (خطة فارغة) حتى لا يسبق
  /// إلغاءٌ مزامنةً جارية أو يتداخل معها. منذ E5 لا يُستدعى إلا عند
  /// تعطيل المستخدم الصريح لكل الإشعارات والتذكيرات؛ فشل الجلب أو
  /// البيانات التجريبية لا يلمس الجدولة أبداً.
  Future<void> cancelAll() async {
    await initialize();
    await _engine.sync(const [], bypassDoNotDisturb: false);
  }

  Future<int> pendingCount() async {
    await initialize();
    final pending = await _plugin.pendingNotificationRequests();
    return pending.length;
  }

  /// اختبار فوري من الإعدادات: أذان كامل أو تنبيه قصير الآن.
  Future<void> showTestNotification({required bool fullAdhan}) async {
    await initialize();
    final item = PlannedNotification(
      id: 9999,
      kind: PlannedNotificationKind.prayerTime,
      when: DateTime.now(),
      title: fullAdhan ? 'اختبار أذان رفيق' : 'اختبار تنبيه رفيق',
      body: fullAdhan
          ? 'هذا صوت أذان الحرم كما سيصلك عند وقت الصلاة'
          : 'هذا التنبيه القصير كما سيصلك قبل الصلاة',
      sound: fullAdhan ? AdhanSound.fullAdhan : AdhanSound.shortAlert,
    );
    await _plugin.show(
      id: item.id,
      title: item.title,
      body: item.body,
      notificationDetails: NotificationDetails(
        android: _detailsFor(item, bypassDoNotDisturb: false),
      ),
      payload: 'test',
    );
  }
}

/// تنفيذ [NotificationBackend] فوق الحزمة الفعلية. فشل إشعار واحد
/// يرجع false ولا يوقف الخطة؛ التحقق في المحرك يقرر النقص الحقيقي.
class _PluginBackend implements NotificationBackend {
  _PluginBackend(this._service);
  final NotificationService _service;

  @override
  Future<bool> canScheduleExact() => _service.canScheduleExact();

  @override
  Future<bool> schedule(
    PlannedNotification item, {
    required bool exact,
    required bool bypassDoNotDisturb,
  }) async {
    try {
      await _service._plugin.zonedSchedule(
        id: item.id,
        title: item.title,
        body: item.body,
        // لحظة مطلقة بتوقيت الجهاز: TZDateTime من DateTime المحلي
        // يحفظ اللحظة نفسها مهما كان اسم المنطقة، فلا نحتاج حزمة
        // إضافية لمعرفة اسم منطقة الجهاز.
        scheduledDate: tz.TZDateTime.from(item.when, tz.UTC),
        notificationDetails: NotificationDetails(
          android: _service._detailsFor(
            item,
            bypassDoNotDisturb: bypassDoNotDisturb,
          ),
        ),
        androidScheduleMode: exact
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
        payload: item.kind.name,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> cancel(int id) => _service._plugin.cancel(id: id);

  @override
  Future<Set<int>> pendingIds() async {
    final pending = await _service._plugin.pendingNotificationRequests();
    return {for (final request in pending) request.id};
  }
}

class _PreferencesSyncStore implements NotificationSyncStore {
  static const String _key = 'notification_sync_state_v1';

  @override
  Future<String?> read() async =>
      (await SharedPreferences.getInstance()).getString(_key);

  @override
  Future<void> write(String value) async {
    await (await SharedPreferences.getInstance()).setString(_key, value);
  }
}
