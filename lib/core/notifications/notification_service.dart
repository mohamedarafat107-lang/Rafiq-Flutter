import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../features/prayer/prayer_logic.dart';
import '../../features/prayer/prayer_models.dart';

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
  static const String adhanDndChannelId = 'rafiq_adhan_dnd_v1';
  static const String alertChannelId = 'rafiq_alert_v1';
  static const String silentChannelId = 'rafiq_silent_v1';
  static const String remindersChannelId = 'rafiq_reminders_v1';

  /// اسم ملف الأذان في android/app/src/main/res/raw (بدون امتداد).
  static const String adhanRawResource = 'adhan_haram';

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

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
    await android.createNotificationChannel(
      const AndroidNotificationChannel(
        adhanDndChannelId,
        'أذان الصلاة (تجاوز عدم الإزعاج)',
        description: 'أذان كامل يتجاوز وضع عدم الإزعاج إن سمح النظام',
        importance: Importance.max,
        playSound: true,
        sound: adhanSound,
        audioAttributesUsage: AudioAttributesUsage.alarm,
        enableVibration: true,
        bypassDnd: true,
      ),
    );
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
  /// لذلك بعد منح الإذن نعيد إنشاء القناة (حذف ثم إنشاء) في
  /// [recreateDndChannel].
  Future<void> requestNotificationPolicyAccess() async {
    await initialize();
    await _android?.requestNotificationPolicyAccess();
  }

  Future<void> recreateDndChannel() async {
    await initialize();
    final android = _android;
    if (android == null) return;
    await android.deleteNotificationChannel(channelId: adhanDndChannelId);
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

  /// إلغاء الخطة السابقة كلها وجدولة خطة جديدة.
  /// يرجع عدد ما جُدول فعلاً، وهل كانت الجدولة دقيقة أم تقريبية.
  Future<({int scheduled, bool exact})> schedulePlan(
    List<PlannedNotification> plan, {
    required bool bypassDoNotDisturb,
  }) async {
    await initialize();
    await _plugin.cancelAllPendingNotifications();
    final exact = await canScheduleExact();
    final mode = exact
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;
    var scheduled = 0;
    for (final item in plan) {
      try {
        await _plugin.zonedSchedule(
          id: item.id,
          title: item.title,
          body: item.body,
          // لحظة مطلقة بتوقيت الجهاز: TZDateTime من DateTime المحلي
          // يحفظ اللحظة نفسها مهما كان اسم المنطقة، فلا نحتاج حزمة
          // إضافية لمعرفة اسم منطقة الجهاز.
          scheduledDate: tz.TZDateTime.from(item.when, tz.UTC),
          notificationDetails: NotificationDetails(
            android: _detailsFor(
              item,
              bypassDoNotDisturb: bypassDoNotDisturb,
            ),
          ),
          androidScheduleMode: mode,
          payload: item.kind.name,
        );
        scheduled++;
      } catch (_) {
        // إشعار واحد فاشل (وقت ماضٍ عند التسليم مثلاً) لا يوقف الباقي.
      }
    }
    return (scheduled: scheduled, exact: exact);
  }

  Future<void> cancelAll() async {
    await initialize();
    await _plugin.cancelAllPendingNotifications();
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
