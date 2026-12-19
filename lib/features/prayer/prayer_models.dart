/// نماذج المرحلة السادسة: الصلوات الست، المحافظات المصرية، طرق الحساب،
/// وإعدادات المواقيت والأذان. ملف نقي بلا Flutter حتى يُختبر منطقياً.

import '../../core/utils/tolerant_json.dart';

/// الصلوات المعروضة: الخمس المفروضة + الشروق (ليس صلاة، لكنه وقت مهم
/// ويُعرض معها كما في كل تطبيقات المواقيت).
enum PrayerKey {
  fajr('الفجر', 'Fajr', true),
  sunrise('الشروق', 'Sunrise', false),
  dhuhr('الظهر', 'Dhuhr', true),
  asr('العصر', 'Asr', true),
  maghrib('المغرب', 'Maghrib', true),
  isha('العشاء', 'Isha', true);

  const PrayerKey(this.arabicName, this.aladhanKey, this.isObligatory);

  final String arabicName;

  /// مفتاح الوقت في استجابة Aladhan.
  final String aladhanKey;

  /// الشروق ليس صلاة مفروضة: لا أذان له افتراضياً ولا يُحسب «الصلاة القادمة».
  final bool isObligatory;

  static PrayerKey? fromName(String name) {
    for (final key in PrayerKey.values) {
      if (key.name == name) return key;
    }
    return null;
  }
}

/// صوت إشعار الصلاة كما يختاره المستخدم لكل صلاة على حدة.
/// على أندرويد 8+ الصوت مرتبط بقناة الإشعار، لذلك كل اختيار = قناة مستقلة
/// (انظر notification_service.dart وحدود النظام في PHASE6-REPORT.md).
enum AdhanSound {
  /// أذان الحرم الكامل من ملف raw مضمّن في التطبيق.
  fullAdhan('أذان كامل (الحرم)'),

  /// صوت تنبيه النظام القصير.
  shortAlert('تنبيه قصير'),

  /// إشعار صامت يظهر فقط.
  silent('صامت');

  const AdhanSound(this.label);
  final String label;

  static AdhanSound? tryFromName(String? name) {
    for (final sound in AdhanSound.values) {
      if (sound.name == name) return sound;
    }
    return null;
  }

  static AdhanSound fromName(String? name) =>
      tryFromName(name) ?? AdhanSound.fullAdhan;
}

/// إعدادات إشعار صلاة واحدة (تفعيل/صوت/تنبيه مبكر/إقامة).
class PrayerNotificationSetting {
  const PrayerNotificationSetting({
    required this.enabled,
    required this.sound,
    this.preAlertMinutes = 0,
    this.iqamaEnabled = false,
    this.iqamaMinutes = 15,
  });

  final bool enabled;
  final AdhanSound sound;

  /// تنبيه قبل الصلاة بعدد الدقائق (0 = بدون تنبيه مبكر).
  final int preAlertMinutes;

  /// إشعار إقامة بعد الصلاة.
  final bool iqamaEnabled;
  final int iqamaMinutes;

  PrayerNotificationSetting copyWith({
    bool? enabled,
    AdhanSound? sound,
    int? preAlertMinutes,
    bool? iqamaEnabled,
    int? iqamaMinutes,
  }) {
    return PrayerNotificationSetting(
      enabled: enabled ?? this.enabled,
      sound: sound ?? this.sound,
      preAlertMinutes: preAlertMinutes ?? this.preAlertMinutes,
      iqamaEnabled: iqamaEnabled ?? this.iqamaEnabled,
      iqamaMinutes: iqamaMinutes ?? this.iqamaMinutes,
    );
  }

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'sound': sound.name,
        'preAlertMinutes': preAlertMinutes,
        'iqamaEnabled': iqamaEnabled,
        'iqamaMinutes': iqamaMinutes,
      };

  factory PrayerNotificationSetting.fromJson(
    Map<String, dynamic> json, {
    required PrayerNotificationSetting fallback,
  }) {
    // E11: حقل تالف = افتراضيه وحده. صوت مجهول/خاطئ النوع يرجع
    // لافتراضي هذه الصلاة نفسها (الشروق تنبيه قصير لا أذان كامل)،
    // وقصّ الدقائق كما كان قائماً. السليم يمر كما هو بتاتاً.
    return PrayerNotificationSetting(
      enabled: jsonBool(json['enabled'], fallback.enabled),
      sound:
          AdhanSound.tryFromName(jsonString(json['sound'])) ?? fallback.sound,
      preAlertMinutes: jsonIntClamped(json['preAlertMinutes'], 0, 0, 60),
      iqamaEnabled: jsonBool(json['iqamaEnabled'], false),
      iqamaMinutes: jsonIntClamped(json['iqamaMinutes'], 15, 1, 60),
    );
  }
}

/// الافتراضي: الخمس بأذان كامل، والشروق معطّل (تنبيه قصير إن فعّله المستخدم).
PrayerNotificationSetting defaultNotificationSetting(PrayerKey key) {
  if (key == PrayerKey.sunrise) {
    return const PrayerNotificationSetting(
      enabled: false,
      sound: AdhanSound.shortAlert,
    );
  }
  return const PrayerNotificationSetting(
    enabled: true,
    sound: AdhanSound.fullAdhan,
  );
}

/// محافظة مصرية بإحداثيات عاصمتها (اختيار يدوي للموقع).
class EgyptianGovernorate {
  const EgyptianGovernorate(
    this.id,
    this.name,
    this.capital,
    this.latitude,
    this.longitude,
  );

  final String id;
  final String name;
  final String capital;
  final double latitude;
  final double longitude;

  String get label => name == capital ? name : '$name – $capital';
}

/// المحافظات السبع والعشرون بإحداثيات عواصمها.
const List<EgyptianGovernorate> egyptianGovernorates = [
  EgyptianGovernorate('cairo', 'القاهرة', 'القاهرة', 30.0444, 31.2357),
  EgyptianGovernorate('giza', 'الجيزة', 'الجيزة', 30.0131, 31.2089),
  EgyptianGovernorate(
      'alexandria', 'الإسكندرية', 'الإسكندرية', 31.2001, 29.9187),
  EgyptianGovernorate('qalyubia', 'القليوبية', 'بنها', 30.4667, 31.1833),
  EgyptianGovernorate('dakahlia', 'الدقهلية', 'المنصورة', 31.0409, 31.3785),
  EgyptianGovernorate('sharqia', 'الشرقية', 'الزقازيق', 30.5877, 31.5020),
  EgyptianGovernorate('gharbia', 'الغربية', 'طنطا', 30.7865, 31.0004),
  EgyptianGovernorate('monufia', 'المنوفية', 'شبين الكوم', 30.5549, 31.0076),
  EgyptianGovernorate('beheira', 'البحيرة', 'دمنهور', 31.0341, 30.4682),
  EgyptianGovernorate(
      'kafr_el_sheikh', 'كفر الشيخ', 'كفر الشيخ', 31.1107, 30.9388),
  EgyptianGovernorate('damietta', 'دمياط', 'دمياط', 31.4175, 31.8144),
  EgyptianGovernorate('port_said', 'بورسعيد', 'بورسعيد', 31.2653, 32.3019),
  EgyptianGovernorate(
      'ismailia', 'الإسماعيلية', 'الإسماعيلية', 30.5965, 32.2715),
  EgyptianGovernorate('suez', 'السويس', 'السويس', 29.9668, 32.5498),
  EgyptianGovernorate('north_sinai', 'شمال سيناء', 'العريش', 31.1325, 33.7984),
  EgyptianGovernorate('south_sinai', 'جنوب سيناء', 'الطور', 28.2364, 33.6223),
  EgyptianGovernorate('fayoum', 'الفيوم', 'الفيوم', 29.3084, 30.8428),
  EgyptianGovernorate('beni_suef', 'بني سويف', 'بني سويف', 29.0661, 31.0994),
  EgyptianGovernorate('minya', 'المنيا', 'المنيا', 28.1099, 30.7503),
  EgyptianGovernorate('asyut', 'أسيوط', 'أسيوط', 27.1809, 31.1837),
  EgyptianGovernorate('sohag', 'سوهاج', 'سوهاج', 26.5570, 31.6948),
  EgyptianGovernorate('qena', 'قنا', 'قنا', 26.1642, 32.7267),
  EgyptianGovernorate('luxor', 'الأقصر', 'الأقصر', 25.6872, 32.6396),
  EgyptianGovernorate('aswan', 'أسوان', 'أسوان', 24.0889, 32.8998),
  EgyptianGovernorate('red_sea', 'البحر الأحمر', 'الغردقة', 27.2579, 33.8116),
  EgyptianGovernorate(
      'new_valley', 'الوادي الجديد', 'الخارجة', 25.4390, 30.5589),
  EgyptianGovernorate('matrouh', 'مطروح', 'مرسى مطروح', 31.3543, 27.2373),
];

/// هل هذا معرّف محافظة معروف فعلاً؟ (E11: المجهول لا يُمرَّر
/// صامتاً كأنه اختيار، بل يرجع حقلُه وحده للافتراضي عند القراءة.)
bool isKnownGovernorateId(String? id) =>
    egyptianGovernorates.any((governorate) => governorate.id == id);

EgyptianGovernorate governorateById(String? id) {
  for (final governorate in egyptianGovernorates) {
    if (governorate.id == id) return governorate;
  }
  return egyptianGovernorates.first;
}

/// طريقة حساب مواقيت في Aladhan (الرقم هو معامل method في الـAPI).
class CalculationMethodOption {
  const CalculationMethodOption(this.id, this.label);
  final int id;
  final String label;
}

const List<CalculationMethodOption> calculationMethods = [
  CalculationMethodOption(5, 'مصر – الهيئة المصرية العامة للمساحة'),
  CalculationMethodOption(3, 'رابطة العالم الإسلامي'),
  CalculationMethodOption(4, 'أم القرى – مكة المكرمة'),
  CalculationMethodOption(2, 'أمريكا الشمالية (ISNA)'),
  CalculationMethodOption(1, 'كراتشي – جامعة العلوم الإسلامية'),
  CalculationMethodOption(8, 'منطقة الخليج'),
  CalculationMethodOption(9, 'الكويت'),
  CalculationMethodOption(10, 'قطر'),
  CalculationMethodOption(11, 'سنغافورة'),
  CalculationMethodOption(13, 'تركيا – الشؤون الدينية'),
  CalculationMethodOption(12, 'فرنسا – اتحاد المنظمات الإسلامية'),
  CalculationMethodOption(0, 'الجعفري (الشيعة الاثنا عشرية)'),
];

/// هل هذه طريقة من قائمة الخيارات فعلاً؟ (E11: أي رقم آخر لا يذهب
/// للـAPI، بل يرجع حقلُه وحده لطريقة مصر عند القراءة.)
bool isKnownCalculationMethod(int? id) =>
    calculationMethods.any((method) => method.id == id);

String calculationMethodLabel(int id) {
  for (final method in calculationMethods) {
    if (method.id == id) return method.label;
  }
  return 'طريقة $id';
}

/// مصدر موقع المواقيت.
enum LocationMode {
  /// إحداثيات GPS محفوظة من آخر تحديد ناجح.
  gps,

  /// محافظة مختارة يدوياً من القائمة.
  manual,
}

/// إعدادات المواقيت والأذان الكاملة، محفوظة محلياً.
class PrayerSettings {
  const PrayerSettings({
    this.locationMode = LocationMode.manual,
    this.governorateId = 'cairo',
    this.gpsLatitude,
    this.gpsLongitude,
    this.gpsLabel,
    this.methodId = 5,
    this.school = 0,
    this.tuneMinutes = const {},
    this.notificationsEnabled = true,
    this.bypassDoNotDisturb = false,
    this.perPrayer = const {},
  });

  final LocationMode locationMode;
  final String governorateId;
  final double? gpsLatitude;
  final double? gpsLongitude;
  final String? gpsLabel;

  /// طريقة الحساب (افتراضي مصر = 5).
  final int methodId;

  /// مذهب العصر: 0 شافعي (الجمهور)، 1 حنفي — معامل school في Aladhan.
  final int school;

  /// فروق يدوية بالدقائق لكل صلاة (تُرسل tune إلى Aladhan).
  final Map<PrayerKey, int> tuneMinutes;

  /// مفتاح عام لكل إشعارات الصلاة.
  final bool notificationsEnabled;

  /// طلب تجاوز «عدم الإزعاج» لقناة الأذان (يحتاج إذن النظام الخاص).
  final bool bypassDoNotDisturb;

  final Map<PrayerKey, PrayerNotificationSetting> perPrayer;

  bool get hasGpsLocation => gpsLatitude != null && gpsLongitude != null;

  /// الإحداثيات الفعلية المستخدمة في الحساب الآن.
  ({double latitude, double longitude, String label}) get effectiveLocation {
    if (locationMode == LocationMode.gps && hasGpsLocation) {
      return (
        latitude: gpsLatitude!,
        longitude: gpsLongitude!,
        label: gpsLabel ?? 'موقعي الحالي',
      );
    }
    final governorate = governorateById(governorateId);
    return (
      latitude: governorate.latitude,
      longitude: governorate.longitude,
      label: governorate.label,
    );
  }

  int tuneFor(PrayerKey key) => (tuneMinutes[key] ?? 0).clamp(-30, 30);

  PrayerNotificationSetting notificationFor(PrayerKey key) =>
      perPrayer[key] ?? defaultNotificationSetting(key);

  /// بصمة الإعدادات المؤثرة في المواقيت نفسها: تُستخدم مفتاحاً للتخزين
  /// المحلي حتى لا تُعرض مواقيت محسوبة بإعدادات قديمة على أنها الحالية.
  String get timesFingerprint {
    final location = effectiveLocation;
    final tune = PrayerKey.values.map(tuneFor).join(',');
    return 'lat=${location.latitude.toStringAsFixed(4)}'
        '|lng=${location.longitude.toStringAsFixed(4)}'
        '|method=$methodId|school=$school|tune=$tune';
  }

  PrayerSettings copyWith({
    LocationMode? locationMode,
    String? governorateId,
    double? gpsLatitude,
    double? gpsLongitude,
    String? gpsLabel,
    int? methodId,
    int? school,
    Map<PrayerKey, int>? tuneMinutes,
    bool? notificationsEnabled,
    bool? bypassDoNotDisturb,
    Map<PrayerKey, PrayerNotificationSetting>? perPrayer,
  }) {
    return PrayerSettings(
      locationMode: locationMode ?? this.locationMode,
      governorateId: governorateId ?? this.governorateId,
      gpsLatitude: gpsLatitude ?? this.gpsLatitude,
      gpsLongitude: gpsLongitude ?? this.gpsLongitude,
      gpsLabel: gpsLabel ?? this.gpsLabel,
      methodId: methodId ?? this.methodId,
      school: school ?? this.school,
      tuneMinutes: tuneMinutes ?? this.tuneMinutes,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      bypassDoNotDisturb: bypassDoNotDisturb ?? this.bypassDoNotDisturb,
      perPrayer: perPrayer ?? this.perPrayer,
    );
  }

  PrayerSettings withTune(PrayerKey key, int minutes) {
    final updated = Map<PrayerKey, int>.of(tuneMinutes);
    if (minutes == 0) {
      updated.remove(key);
    } else {
      updated[key] = minutes.clamp(-30, 30);
    }
    return copyWith(tuneMinutes: updated);
  }

  PrayerSettings withNotification(
    PrayerKey key,
    PrayerNotificationSetting setting,
  ) {
    final updated = Map<PrayerKey, PrayerNotificationSetting>.of(perPrayer);
    updated[key] = setting;
    return copyWith(perPrayer: updated);
  }

  Map<String, dynamic> toJson() => {
        'locationMode': locationMode.name,
        'governorateId': governorateId,
        'gpsLatitude': gpsLatitude,
        'gpsLongitude': gpsLongitude,
        'gpsLabel': gpsLabel,
        'methodId': methodId,
        'school': school,
        'tuneMinutes': {
          for (final entry in tuneMinutes.entries) entry.key.name: entry.value,
        },
        'notificationsEnabled': notificationsEnabled,
        'bypassDoNotDisturb': bypassDoNotDisturb,
        'perPrayer': {
          for (final entry in perPrayer.entries)
            entry.key.name: entry.value.toJson(),
        },
      };

  factory PrayerSettings.fromJson(Map<String, dynamic> json) {
    final tune = <PrayerKey, int>{};
    final rawTune = json['tuneMinutes'];
    if (rawTune is Map) {
      rawTune.forEach((name, value) {
        final key = PrayerKey.fromName('$name');
        final minutes = jsonInt(value);
        if (key != null && minutes != null) {
          tune[key] = minutes.clamp(-30, 30);
        }
      });
    }
    final perPrayer = <PrayerKey, PrayerNotificationSetting>{};
    final rawPerPrayer = json['perPrayer'];
    if (rawPerPrayer is Map) {
      rawPerPrayer.forEach((name, value) {
        final key = PrayerKey.fromName('$name');
        if (key != null && value is Map) {
          perPrayer[key] = PrayerNotificationSetting.fromJson(
            Map<String, dynamic>.from(value),
            fallback: defaultNotificationSetting(key),
          );
        }
      });
    }
    // E11 — متسامحة حقلاً حقلاً، وهي أخطر نقطة في البند: التحويلات
    // الصارمة القديمة (`as String?` ونحوها) كانت ترمي عند أول نوع
    // خاطئ فيسقط ملف الإعدادات كله للقاهرة بسبب حقل واحد.
    // - إحداثيات GPS: زوج واحد لا يتجزأ. خط عرض خارج ±90 أو طول
    //   خارج ±180 أو طرف مفقود/خاطئ النوع = لا موقع GPS، فيعمل
    //   البديل اليدوي القائم بمحافظة المستخدم نفسها. لا قصّ إلى
    //   القطب: مواقيت لمكان مستحيل أكذب من غياب GPS. (0,0 إحداثي
    //   صالح لا يُرفض.)
    // - طريقة خارج قائمة الخيارات = مصر 5، ومحافظة مجهولة =
    //   القاهرة، كلٌّ في حقله وحده وباقي الإعدادات سليمة.
    // - الإعدادات السليمة (دمنهور/البحيرة، طريقة مصر، فروقها
    //   وإشعاراتها) تمر كما هي بتاتاً — اختبار قبول صريح.
    final latitude = jsonDouble(json['gpsLatitude']);
    final longitude = jsonDouble(json['gpsLongitude']);
    final gpsValid = latitude != null &&
        longitude != null &&
        latitude >= -90 &&
        latitude <= 90 &&
        longitude >= -180 &&
        longitude <= 180;
    final governorateId = jsonString(json['governorateId']);
    final methodId = jsonInt(json['methodId']);
    return PrayerSettings(
      locationMode: json['locationMode'] == LocationMode.gps.name
          ? LocationMode.gps
          : LocationMode.manual,
      governorateId:
          isKnownGovernorateId(governorateId) ? governorateId! : 'cairo',
      gpsLatitude: gpsValid ? latitude : null,
      gpsLongitude: gpsValid ? longitude : null,
      gpsLabel: gpsValid ? jsonString(json['gpsLabel']) : null,
      methodId: isKnownCalculationMethod(methodId) ? methodId! : 5,
      school: jsonInt(json['school']) == 1 ? 1 : 0,
      tuneMinutes: tune,
      notificationsEnabled: jsonBool(json['notificationsEnabled'], true),
      bypassDoNotDisturb: jsonBool(json['bypassDoNotDisturb'], false),
      perPrayer: perPrayer,
    );
  }
}
