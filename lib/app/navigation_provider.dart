import 'package:flutter_riverpod/flutter_riverpod.dart';

/// مؤشر التبويب الحالي في الشريط السفلي (5 تبويبات).
/// في ملف مستقل حتى تستطيع الرئيسية الوصول السريع للتبويبات
/// دون استيراد دائري مع router.
final shellTabProvider = StateProvider<int>((ref) => 0);
