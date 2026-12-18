import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/notifications/notification_service.dart';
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

class _RafiqShellState extends ConsumerState<RafiqShell> {
  /// E7: علم دائم جديد فقط؛ مفاتيح بيانات المستخدم لا تُمسّ.
  static const _permissionRequestedKey = 'notification_permission_requested_v1';

  @override
  void initState() {
    super.initState();
    // بعد أول عرض للرئيسية، لا قبلها: سياق قبل حوار النظام.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _maybeRequestPermissionOnce(),
    );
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
