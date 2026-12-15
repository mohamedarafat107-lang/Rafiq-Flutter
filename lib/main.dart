import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/rafiq_app.dart';
import 'core/notifications/notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // تهيئة الإشعارات وقنوات الأذان مبكراً؛ فشلها لا يمنع فتح التطبيق،
  // والمزامنة في الهيكل تعيد المحاولة والجدولة بعد الإقلاع.
  try {
    await NotificationService.instance.initialize();
  } catch (_) {
    // تُعاد المحاولة عند أول مزامنة.
  }
  runApp(const ProviderScope(child: RafiqApp()));
}
