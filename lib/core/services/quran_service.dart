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
/// E4 — كاش أولاً: المخزّن الصالح يُعرض فوراً بلا شبكة أصلاً، لا
/// انتظار مهلة ولا تحديث خلفي. النص العثماني وقائمة السور ثابتان
/// لا يتقادمان، وإعادة جلبهما كل فتح كانت انتظاراً بلا فائدة
/// وخطر استبدال سليم محفوظ بردّ سيرفر أحدث لم يُتحقق منه أكثر.
/// الشبكة لما لم يُخزَّن صالحاً بعد وحده. النص الناقص أو المختل
/// التسلسل لا يُخزَّن ولا يُعرض كأنه كامل، وكاش تالف لا يُمسح:
/// يُتجاهل للشبكة، ولا يُكتب فوقه إلا ردّ صالح كامل.
class QuranService {
  QuranService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const String sourceLabel = 'المصدر: AlQuran Cloud — الرسم العثماني';
  static const String _surahsCacheKey = 'quran_surahs_v1';
  static String _surahCacheKey(int n) => 'quran_surah_${n}_uthmani_v1';

  /// قائمة سور تصلح للعرض والتخزين: 114، أرقامها 1..114 بلا
  /// تكرار، ولكل سورة عدد آيات موجب. عدد وحده كان يقبل رداً
  /// مختلاً بنفس العدد (حدّ E10 الأدنى هنا، لا ادعاء إغلاقها).
  bool _isSoundSurahList(List<SurahInfo> surahs) =>
      surahs.length == 114 &&
      surahs.map((surah) => surah.number).toSet().length == 114 &&
      surahs.every(
        (surah) =>
            surah.number >= 1 && surah.number <= 114 && surah.numberOfAyahs > 0,
      );

  /// نص يصلح للعرض والتخزين: كامل العدد، وآياته 1..ن بالترتيب،
  /// ولا نص فارغ. لا مساس بحرف من النص نفسه؛ فحص بنية فقط.
  bool _isSoundSurahText(SurahText text) =>
      text.isComplete &&
      [
        for (var i = 0; i < text.ayahs.length; i++)
          text.ayahs[i].numberInSurah == i + 1 &&
              text.ayahs[i].text.trim().isNotEmpty,
      ].every((sound) => sound);

  /// قائمة السور الـ114. محفوظ صالح فوراً، وإلا شبكة، وإلا استثناء واضح.
  Future<({List<SurahInfo> surahs, bool fromCache})> fetchSurahs() async {
    final cached = await _cachedSurahs();
    if (cached != null) return (surahs: cached, fromCache: true);
    try {
      final response = await _client
          .get(Uri.https('api.alquran.cloud', '/v1/surah'))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final body = jsonDecode(response.body) as Map<String, dynamic>;
        final data = body['data'] as List<dynamic>?;
        if (data != null) {
          final surahs = data
              .map((e) => SurahInfo.fromJson(e as Map<String, dynamic>))
              .toList();
          // لا يُخزَّن ولا يُعرض إلا صالح كامل؛ ردّ مختل لا يدهس شيئاً.
          if (_isSoundSurahList(surahs)) {
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString(_surahsCacheKey, jsonEncode(data));
            return (surahs: surahs, fromCache: false);
          }
        }
      }
    } catch (_) {
      // لا محفوظ صالحاً أصلاً (فُحص أولاً): استثناء واضح.
    }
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
      final surahs = data
          .map((e) => SurahInfo.fromJson(e as Map<String, dynamic>))
          .toList();
      return _isSoundSurahList(surahs) ? surahs : null;
    } catch (_) {
      return null;
    }
  }

  /// نص سورة كامل بالرسم العثماني. محفوظ صالح فوراً بلا شبكة،
  /// وإلا شبكة لما لم يُخزَّن بعد وحده.
  Future<SurahText> fetchSurah(SurahInfo info) async {
    final cached = await _cachedSurah(info);
    if (cached != null) return cached;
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
          if (_isSoundSurahText(result)) {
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
      // لا محفوظ صالحاً أصلاً (فُحص أولاً): استثناء واضح.
    }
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
      // لا نعرض نصاً ناقصاً أو مختلاً كأنه كامل، ولا نمسحه.
      return _isSoundSurahText(result) ? result : null;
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
