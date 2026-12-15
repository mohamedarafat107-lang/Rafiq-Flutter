import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/prayer_times_service.dart';
import '../../shared/models/prayer_time.dart';

final prayerTimesServiceProvider = Provider<PrayerTimesService>(
  (ref) => PrayerTimesService(),
);

/// مواقيت اليوم (Aladhan طريقة 5، القاهرة) مع الهجري.
/// عند فشل الشبكة ترجع الخدمة بيانات تجريبية موسومة isDemo.
final todayPrayersProvider = FutureProvider<DayPrayers>(
  (ref) => ref.watch(prayerTimesServiceProvider).fetchToday(),
);
