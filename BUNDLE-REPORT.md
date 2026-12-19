# الحزمة الكبيرة — بناء ب + E4 كاش أولاً + الواجهة الداخلية

**2026-12-19، محلي فقط، لا رفع ولا بناء APK بعد. الإصدار 2.0.18+27**
(بناء ب لم يُبنَ لوحده، فالحزمة كلها تثبيت واحد فوق 2.0.17).
اعتماد عرفات: «حزمة كبيرة: ب + كاش + واجهة» — اختبارات منفصلة لكل
حتة، ورمضان/النسخ الاحتياطي/التوقيع خارجها ببواباتها.

**التحقق المجمع المستقل:** `flutter test` كاملة **178/178**،
و`flutter analyze` بلا أخطاء (6 معلومات قائمة قبلاً). 145 بناء ب
(منها 14 ب) + 14 E4 + 19 واجهة، بلا رجعة.

## الحتت الثلاث

1. **بناء ب** (`DATA-FIXES-B-REPORT.md`): E12 منتصف ليل الواجهة،
   E14 تقدم فعلي فقط بقرار عرفات للقديم، صوت حبة مسبحة أصلي
   اختياري يحترم الصامت بلا مكتبة. ملحوظة: سطر «لا مرحلة ج قبل
   بوابة هاتف» في تقرير ب تجاوزه اعتماد عرفات للحزمة المجمعة؛
   بوابة الهاتف صارت للحزمة كلها.
2. **E4 كاش أولاً** (`E4-REPORT.md`): مواقيت محفوظة مكتملة التغطية
   فوراً والتحديث القائم خلفها، تجريبي لا يُنزّل محفوظاً معروضاً،
   فشل يُبقي البايتات بتاتاً، نافذة ناقصة لا تُعرض فورية حتى لا
   تُلغى أذانات صالحة، توحيد طلبات الشهر، قرآن صالح بصفر طلبات
   وتالف لا يُعرض ولا يُمسح. وسم صادق: «تعذر التحديث» عند فشل
   فعلي فقط.
3. **الواجهة** (`HOME-REDESIGN-REPORT.md`): بطل صورة مسجد بفترة
   الصلاة بمنطق الويدجت المختبر، عدّاد حي معزول مقيس باختبار
   بناء، الست في بطاقة (٣×٢ عند ضيق/خط كبير)، جمعة ذهبية بشارة،
   داكن زمردي عميق، أذكار اليوم خطاً زمنياً بفتح مباشر، شاشة
   صلاة بنفس الروح. أصول 380,430 بايت تحت ميزانية 400KB يحرسها
   اختبار.

## [كود] [آلي] [محاكاة]
التفاصيل والأدلة في التقارير الثلاثة؛ المجمع هنا 178/178.

## [هاتف] — بوابة واحدة على A52 بعد البناء
- تحديث فوق 2.0.17 وبياناته كما هي: دمنهور، طريقة مصر، سبحة،
  تقدم ومفضلة.
- الرئيسية الجديدة: صورة الفترة، عدّاد ثوانٍ حي، ست مقروءة
  والقادمة واضحة، تمرير سلس، داكن وفاتح، خط كبير إن أمكن.
- صوت الحبة بعد تفعيل «صوت عند العدّ» وصمتها في الصامت.
- تخطي ذكر بلا إكمال كاذب؛ قسم كامل يُسجل.
- طيران + فتح بارد: مواقيت فورية موسومة، ثم نت بلا وميض خطأ،
  وأذان/ويدجت سليمان.
- جمعة ومنتصف ليل الواجهة إن صادفا، وإلا محاكاة موثقة.

## [غير مختبر]
Kotlin الحبة أول تصريف في CI؛ سلاسة/فك صورة ومستوى صوت على A52؛
كلفة مزامنة مزدوجة محتملة في فتح بارد وبطارية مؤقّت الثانية؛
قرآن محفوظ بلا مسار إعادة تنزيل صريح؛ خط Tajawal/Amiri الحقيقي
على الهاتف.

## ملفات الرفع الكاملة
- بناء ب: جديد `lib/core/utils/day_rollover.dart`،
  `lib/core/audio/bead_sound.dart`، `test/data_fixes_b_test.dart`،
  `android/app/src/main/res/raw/tasbeeh_bead.wav`،
  `android/app/src/main/res/raw/tasbeeh_goal.wav`،
  `DATA-FIXES-B-REPORT.md`؛ معدّل
  `lib/features/azkar/azkar_models.dart`،
  `lib/features/tasbeeh/tasbeeh_screen.dart`،
  `android/app/src/main/kotlin/com/arafat/rafiq/MainActivity.kt`،
  `android/app/src/main/res/raw/keep.xml`، `pubspec.yaml`
  (وشاشات مشتركة أدناه بصورتها النهائية)
- E4: معدّل `lib/core/services/prayer_times_service.dart`،
  `lib/core/services/quran_service.dart`،
  `lib/features/prayer/prayer_providers.dart`؛ جديد
  `test/e4_cache_first_test.dart`، `E4-REPORT.md`
- الواجهة: جديد `lib/features/prayer/prayer_hero.dart`،
  `lib/features/home/azkar_timeline.dart`،
  `test/home_redesign_test.dart`، `HOME-REDESIGN-REPORT.md`،
  `assets/images/hero_mosque_{dawn,day,sunset,night}.webp` و12
  أيقونة `assets/images/prayer_ic_*.png`؛ معدّل
  `lib/features/home/home_screen.dart`،
  `lib/features/prayer/prayer_screen.dart`،
  `lib/features/friday/friday_theme.dart`،
  `lib/features/azkar/azkar_screen.dart`،
  `lib/features/azkar/azkar_session_screen.dart`،
  `lib/features/quran/quran_screen.dart`،
  `lib/features/quran/surah_reader_screen.dart`
- هذا التقرير `BUNDLE-REPORT.md`
- **لا يُرفع:** `pubspec.lock`
