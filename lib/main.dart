import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/rafiq_app.dart';
import 'core/notifications/notification_service.dart';
import 'core/storage/user_backup.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // تهيئة الإشعارات وقنوات الأذان مبكراً؛ فشلها لا يمنع فتح التطبيق،
  // والمزامنة في الهيكل تعيد المحاولة والجدولة بعد الإقلاع.
  try {
    await NotificationService.instance.initialize();
  } catch (_) {
    // تُعاد المحاولة عند أول مزامنة.
  }
  // استرجاع نسخة لم يكتمل (قتل منتصف استيراد): الجورنال يرجع
  // ببيانات ما قبل الاستيراد كاملة قبل أن يقرأ أي قسم بياناته.
  // فشله لا يمنع الفتح؛ الجورنال باقٍ وبطاقة النسخة في الإعدادات
  // تعلنه، ولا يُمحى صامتاً.
  try {
    await recoverPendingImport(await SharedPreferences.getInstance());
  } catch (_) {}
  runApp(const ProviderScope(child: RafiqApp()));
}
