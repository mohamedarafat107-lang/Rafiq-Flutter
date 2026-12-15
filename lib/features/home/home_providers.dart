import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/models/prayer_time.dart';
import '../prayer/prayer_providers.dart';

/// مواقيت الرئيسية من نظام المرحلة السادسة نفسه (موقع وإعدادات المستخدم)،
/// لا قاهرة ثابتة بعد اليوم. عند التعذر ترجع الخدمة بيانات تجريبية موسومة.
final todayPrayersProvider = FutureProvider<DayPrayers>((ref) async {
  final data = await ref.watch(prayerDaysProvider.future);
  return data.todayOrFirst;
});
