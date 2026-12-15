import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../shared/models/quran_models.dart';

/// خدمة القرآن الكريم.
///
/// المصدر الموثوق: AlQuran Cloud (https://api.alquran.cloud) —
/// قائمة السور من /v1/surah ونص الآيات بالرسم العثماني من
/// /v1/surah/{n}/quran-uthmani. لا يُكتب النص يدوياً ولا يُعدَّل.
///
/// دون إنترنت: تُخزَّن قائمة السور ونص كل سورة تُفتح في
/// shared_preferences، ويُعرض المخزّن عند غياب الشبكة. النص
/// الناقص (عدد آيات لا يطابق بيانات السورة) لا يُخزَّن ولا يُعرض
/// كأنه كامل.
class QuranService {
  QuranService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const String sourceLabel = 'المصدر: AlQuran Cloud — الرسم العثماني';
  static const String _surahsCacheKey = 'quran_surahs_v1';
  static String _surahCacheKey(int n) => 'quran_surah_${n}_uthmani_v1';

  /// قائمة السور الـ114. شبكة أولاً، ثم المخزّن، وإلا استثناء واضح.
  Future<({List<SurahInfo> surahs, bool fromCache})> fetchSurahs() async {
    try {
      final response = await _client
          .get(Uri.https('api.alquran.cloud', '/v1/surah'))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final body = jsonDecode(response.body) as Map<String, dynamic>;
        final data = body['data'] as List<dynamic>?;
        if (data != null && data.length == 114) {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_surahsCacheKey, jsonEncode(data));
          return (
            surahs: data
                .map((e) => SurahInfo.fromJson(e as Map<String, dynamic>))
                .toList(),
            fromCache: false,
          );
        }
      }
    } catch (_) {
      // نكمل للمخزّن.
    }
    final cached = await _cachedSurahs();
    if (cached != null) return (surahs: cached, fromCache: true);
    throw const QuranOfflineException(
      'لا يوجد اتصال بالإنترنت، وقائمة السور غير مخزّنة بعد. '
      'اتصل مرة واحدة لتنزيلها ثم ستعمل دون إنترنت.',
    );
  }

  Future<List<SurahInfo>?> _cachedSurahs() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_surahsCacheKey);
    if (raw == null) return null;
    try {
      final data = jsonDecode(raw) as List<dynamic>;
      if (data.length != 114) return null;
      return data
          .map((e) => SurahInfo.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return null;
    }
  }

  /// نص سورة كامل بالرسم العثماني. شبكة أولاً ثم مخزّن كامل فقط.
  Future<SurahText> fetchSurah(SurahInfo info) async {
    try {
      final response = await _client
          .get(Uri.https(
              'api.alquran.cloud', '/v1/surah/${info.number}/quran-uthmani'))
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 200) {
        final body = jsonDecode(response.body) as Map<String, dynamic>;
        final data = body['data'] as Map<String, dynamic>?;
        final ayahsJson = data?['ayahs'] as List<dynamic>?;
        if (ayahsJson != null) {
          final ayahs = ayahsJson
              .map((e) => Ayah.fromJson(e as Map<String, dynamic>))
              .toList();
          final result = SurahText(info: info, ayahs: ayahs);
          if (result.isComplete) {
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString(
              _surahCacheKey(info.number),
              jsonEncode(ayahs.map((a) => a.toJson()).toList()),
            );
            return result;
          }
        }
      }
    } catch (_) {
      // نكمل للمخزّن.
    }
    final cached = await _cachedSurah(info);
    if (cached != null) return cached;
    throw QuranOfflineException(
      'لا يوجد اتصال بالإنترنت، وسورة ${info.shortName} غير مخزّنة بعد. '
      'افتحها مرة واحدة مع الاتصال ثم ستعمل دون إنترنت.',
    );
  }

  Future<SurahText?> _cachedSurah(SurahInfo info) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_surahCacheKey(info.number));
    if (raw == null) return null;
    try {
      final data = jsonDecode(raw) as List<dynamic>;
      final ayahs =
          data.map((e) => Ayah.fromJson(e as Map<String, dynamic>)).toList();
      final result = SurahText(info: info, ayahs: ayahs, fromCache: true);
      // لا نعرض نصاً ناقصاً كأنه كامل.
      return result.isComplete ? result : null;
    } catch (_) {
      return null;
    }
  }

  /// بحث الآيات — بنية جاهزة، تُفعَّل في مرحلة لاحقة.
  /// (AlQuran Cloud يوفر /v1/search/{keyword}/all/quran-uthmani)
  Future<List<AyahSearchResult>> searchAyahs(String keyword) async {
    throw UnimplementedError('بحث الآيات يأتي في مرحلة لاحقة');
  }
}

/// خطأ واضح للمستخدم عند غياب الشبكة والمخزّن معاً.
class QuranOfflineException implements Exception {
  const QuranOfflineException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// تطبيع عربي بسيط للبحث بالاسم: إزالة التشكيل والتطويل
/// وتوحيد الألف والياء والتاء المربوطة.
String normalizeArabic(String input) {
  var s = input.trim();
  // أرقام عربية مشرقية وفارسية إلى أرقام غربية ليعمل البحث بالرقم.
  s = s.replaceAllMapped(RegExp(r'[٠-٩۰-۹]'), (m) {
    final code = m.group(0)!.codeUnitAt(0);
    final digit = code >= 0x06F0 ? code - 0x06F0 : code - 0x0660;
    return '$digit';
  });
  s = s.replaceAll(RegExp(r'[\u064B-\u0652\u0670\u0640]'), '');
  s = s
      .replaceAll(RegExp(r'[إأآٱ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه')
      .replaceAll('ؤ', 'و')
      .replaceAll('ئ', 'ي');
  return s.toLowerCase();
}
