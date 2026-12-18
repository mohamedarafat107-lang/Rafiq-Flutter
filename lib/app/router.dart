import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/notifications/notification_service.dart';
import '../features/azkar/azkar_providers.dart';
import '../features/azkar/azkar_screen.dart';
import '../features/prayer/prayer_logic.dart';
import '../features/home/home_screen.dart';
import '../features/prayer/prayer_screen.dart';
import '../features/qibla/qibla_screen.dart';
import '../features/prayer/prayer_providers.dart';
import '../features/quran/quran_screen.dart';
import 'navigation_provider.dart';

/// تنقّل رفيق الأساسي: شريط سفلي 5 تبويبات.
/// الإعدادات تُفتح من أيقونة الترس في الشريط العلوي (ليست تبويباً سادساً).
class RafiqShell extends ConsumerStatefulWidget {
  const RafiqShell({super.key});

  @override
  ConsumerState<RafiqShell> createState() => _RafiqShellState();
}

class _RafiqShellState extends ConsumerState<RafiqShell>
    with WidgetsBindingObserver {
  /// E7: علم دائم جديد فقط؛ مفاتيح بيانات المستخدم لا تُمسّ.
  static const _permissionRequestedKey = 'notification_permission_requested_v1';

  /// E8: آخر لقطة أذونات معروفة، وحارس منع فحصي استئناف متزامنين.
  NotificationPermissionState? _knownPermissions;
  bool _checkingResume = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // أساس المقارنة من فتح التطبيق: مزامنة الفتح عكست هذه الحالة،
    // فأي اختلاف عند استئناف لاحق تغيّر حقيقي حدث في إعدادات النظام.
    _capturePermissionBaseline();
    // بعد أول عرض للرئيسية، لا قبلها: سياق قبل حوار النظام.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _maybeRequestPermissionOnce(),
    );
  }

  Future<void> _capturePermissionBaseline() async {
    try {
      _knownPermissions ??= await NotificationService.instance
          .permissionState();
    } catch (_) {
      // بلا أساس يصبح أول استئناف هو الأساس، بلا مزامنة عمياء.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _onResumed();
  }

  /// E8: العودة من إعدادات النظام تكفي وحدها، دون قتل التطبيق.
  /// لا تغيّر = لا شيء إطلاقاً. تغيّر منبه دقيق (منح أو سحب) أو سياسة
  /// DND مفعّلة = إبطال مزامنة الإشعارات فقط، فتعيد الجدولة بالنمط
  /// والقناة الصحيحين عبر قفل E2 وجيله ومعرفاته الحتمية، بلا جلب
  /// شبكي جديد (المواقيت من مزودها المحفوظ). إذن إشعارات وحده =
  /// تحديث عرض. فشل المزامنة لا يحدّث الأساس، فيعيد الاستئناف
  /// التالي المحاولة بدل نسيان التغيّر.
  Future<void> _onResumed() async {
    if (_checkingResume) return;
    _checkingResume = true;
    try {
      final after = await NotificationService.instance.permissionState();
      if (!mounted) return;
      ref.read(notificationPermissionDisplayProvider.notifier).state =
          after.notifications;
      final settings = await ref.read(prayerSettingsProvider.future);
      final azkar = ref.read(azkarRemindersProvider);
      final action = resumePermissionAction(
        before: _knownPermissions,
        after: after,
        bypassDoNotDisturbEnabled: settings.bypassDoNotDisturb,
        schedulingEnabled:
            settings.notificationsEnabled ||
            azkar.morningEnabled ||
            azkar.eveningEnabled,
      );
      if (action == ResumePermissionAction.resync ||
          action == ResumePermissionAction.recreateDndAndResync) {
        // قناة التجاوز تضمنها المزامنة نفسها بعد ثبوت المنح وبعلم
        // دائم، فلا بناء مكرر هنا. ننتظر اكتمالها قبل اعتماد الأساس.
        ref.invalidate(prayerSyncProvider);
        await ref.read(prayerSyncProvider.future);
      }
      _knownPermissions = after;
    } catch (_) {
      // تعذر فحص أو مزامنة: الأساس القديم باقٍ، والاستئناف التالي
      // يعيد المحاولة. لا حلقة انتظار ولا إزعاج للمستخدم.
    } finally {
      _checkingResume = false;
    }
  }

  /// E7: طلب إذن الإشعارات مرة واحدة فقط في عمر التثبيت. العلم يُكتب
  /// قبل إظهار الحوار نفسه، فقتل التطبيق أثناءه أو رفض أو «ليس الآن»
  /// لا يصنع طلباً ثانياً أبداً. إذن ممنوح أو إشعارات متوقفة باختيار
  /// المستخدم = لا حوار. لا جدولة هنا: المنبهات قائمة والحجب عند
  /// العرض، والمزامنة العادية تقرأ الإذن الفعلي.
  Future<void> _maybeRequestPermissionOnce() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final settings = await ref.read(prayerSettingsProvider.future);
      final permitted = await NotificationService.instance
          .areNotificationsEnabled();
      if (!shouldRequestNotificationPermissionOnce(
        requestedBefore: prefs.getBool(_permissionRequestedKey) ?? false,
        notificationsPermitted: permitted,
        notificationsEnabled: settings.notificationsEnabled,
      )) {
        return;
      }
      await prefs.setBool(_permissionRequestedKey, true);
      if (!mounted) return;
      final activate = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('إشعارات الأذان'),
          content: const Text(
            'خلّي رفيق يذكّرك بمواقيت الصلاة والأذان في مواعيدها، '
            'حتى لو التطبيق مغلق. يمكنك تغيير هذا الإعداد في أي وقت.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('ليس الآن'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('تفعيل الإشعارات'),
            ),
          ],
        ),
      );
      if (activate == true) {
        await NotificationService.instance.requestNotificationsPermission();
      }
    } catch (_) {
      // تعذر الفحص لا يوقف فتح التطبيق؛ الزر باقٍ في الإعدادات.
    }
  }

  static const _screens = <Widget>[
    HomeScreen(),
    PrayerScreen(),
    QuranScreen(),
    AzkarScreen(),
    QiblaScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final index = ref.watch(shellTabProvider);
    // مزامنة الأذان والويدجت عند فتح التطبيق وكل تغيير إعدادات/موقع/أذكار.
    ref.watch(prayerSyncProvider);
    return Scaffold(
      body: IndexedStack(index: index, children: _screens),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) =>
            ref.read(shellTabProvider.notifier).state = i,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'الرئيسية',
          ),
          NavigationDestination(
            icon: Icon(Icons.mosque_outlined),
            selectedIcon: Icon(Icons.mosque),
            label: 'الصلاة',
          ),
          NavigationDestination(
            icon: Icon(Icons.menu_book_outlined),
            selectedIcon: Icon(Icons.menu_book),
            label: 'القرآن',
          ),
          NavigationDestination(
            icon: Icon(Icons.favorite_outline),
            selectedIcon: Icon(Icons.favorite),
            label: 'الأذكار',
          ),
          NavigationDestination(
            icon: Icon(Icons.explore_outlined),
            selectedIcon: Icon(Icons.explore),
            label: 'القبلة',
          ),
        ],
      ),
    );
  }
}
