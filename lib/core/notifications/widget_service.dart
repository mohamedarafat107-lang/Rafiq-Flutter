import 'package:home_widget/home_widget.dart';

/// خدمة ويدجت الشاشة الرئيسية (المرحلة السادسة) فوق home_widget:
/// Dart يحفظ نصوصاً جاهزة، وكود أندرويد الأصلي (RemoteViews) يعرضها
/// ويتقدّم للصلاة التالية وحده عند كل تحديث. الويدجت نفسه لا يُبنى
/// بـFlutter — هذا حدّ الحزمة والنظام معاً.
class PrayerWidgetService {
  PrayerWidgetService._();

  static final PrayerWidgetService instance = PrayerWidgetService._();

  /// اسم كلاس مستقبل الويدجت في أندرويد (نفس الاسم في المانيفست).
  static const String androidProviderName = 'RafiqPrayerWidgetProvider';
  static const String qualifiedAndroidName =
      'com.arafat.rafiq.RafiqPrayerWidgetProvider';

  /// حفظ بيانات الويدجت وطلب تحديثه فوراً.
  Future<void> update(Map<String, String> data) async {
    try {
      for (final entry in data.entries) {
        await HomeWidget.saveWidgetData<String>(entry.key, entry.value);
      }
      await HomeWidget.updateWidget(
        name: androidProviderName,
        androidName: androidProviderName,
        qualifiedAndroidName: qualifiedAndroidName,
      );
    } catch (_) {
      // الويدجت تحسين إضافي: فشله لا يكسر المواقيت أو الإشعارات.
    }
  }

  /// طلب إضافة الويدجت للشاشة الرئيسية (أندرويد 8+ إن دعمها المشغّل).
  /// يرجع false عند عدم الدعم، وعندها تُعرض تعليمات الإضافة اليدوية.
  Future<bool> requestPin() async {
    try {
      await HomeWidget.requestPinWidget(
        name: androidProviderName,
        androidName: androidProviderName,
        qualifiedAndroidName: qualifiedAndroidName,
      );
      return true;
    } catch (_) {
      return false;
    }
  }
}
