import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rafiq/features/prayer/prayer_models.dart';
import 'package:rafiq/features/prayer/widget_design_logic.dart';

void main() {
  // السبت 19 ديسمبر 2026، مواقيت دمنهور التقريبية من بوابة الهاتف.
  DateTime at(int h, int m, [int day = 19]) => DateTime(2026, 12, day, h, m);
  Map<PrayerKey, DateTime> today([int day = 19]) => {
    PrayerKey.fajr: at(5, 17, day),
    PrayerKey.sunrise: at(6, 51, day),
    PrayerKey.dhuhr: at(11, 55, day),
    PrayerKey.asr: at(14, 41, day),
    PrayerKey.maghrib: at(16, 59, day),
    PrayerKey.isha: at(18, 23, day),
  };

  test('السماء بحدود مواقيت اليوم لا ساعات ثابتة', () {
    expect(widgetSky(at(4, 0), today()), WidgetSky.night);
    expect(widgetSky(at(5, 17), today()), WidgetSky.dawn);
    expect(widgetSky(at(9, 13), today()), WidgetSky.day);
    expect(widgetSky(at(15, 30), today()), WidgetSky.golden);
    expect(widgetSky(at(17, 30), today()), WidgetSky.sunset);
    expect(widgetSky(at(21, 0), today()), WidgetSky.night);
  });

  test('الجمعة ذهبية في نهارها فقط', () {
    // 18 ديسمبر 2026 جمعة.
    expect(DateTime(2026, 12, 18).weekday, DateTime.friday);
    expect(widgetSky(at(9, 0, 18), today(18)), WidgetSky.friday);
    expect(widgetSky(at(15, 30, 18), today(18)), WidgetSky.friday);
    expect(widgetSky(at(5, 40, 18), today(18)), WidgetSky.dawn);
    expect(widgetSky(at(21, 0, 18), today(18)), WidgetSky.night);
  });

  test('التمييز لقادمة اليوم فقط، لا فجر الغد ولا الشروق', () {
    final t = today();
    expect(
      widgetHighlightedKey(t, t[PrayerKey.dhuhr]!.millisecondsSinceEpoch),
      PrayerKey.dhuhr,
    );
    expect(
      widgetHighlightedKey(
        t,
        DateTime(2026, 12, 20, 5, 18).millisecondsSinceEpoch,
      ),
      isNull,
    );
    expect(
      widgetHighlightedKey(t, t[PrayerKey.sunrise]!.millisecondsSinceEpoch),
      isNull,
    );
    expect(widgetHighlightedKey(t, null), isNull);
  });

  test('المضغوط تحت 240dp فقط، والمجهول كامل', () {
    expect(widgetUseCompact(160), isTrue);
    expect(widgetUseCompact(239), isTrue);
    expect(widgetUseCompact(240), isFalse);
    expect(widgetUseCompact(260), isFalse);
    expect(widgetUseCompact(0), isFalse);
    expect(widgetUseCompact(null), isFalse);
  });

  test('عقد التخطيط: عناصر مدعومة فقط وستة أعمدة كاملة في الحالين', () {
    const supported = {
      'FrameLayout',
      'LinearLayout',
      'RelativeLayout',
      'TextView',
      'ImageView',
      'Button',
      'ProgressBar',
      'Chronometer',
      'AnalogClock',
    };
    for (final name in [
      'widget_prayer',
      'widget_prayer_compact',
      'widget_prayer_preview',
    ]) {
      final xml = File(
        'android/app/src/main/res/layout/$name.xml',
      ).readAsStringSync();
      final tags = RegExp(r'<([A-Za-z]+)[\s>]')
          .allMatches(xml.replaceAll(RegExp(r'<!--.*?-->', dotAll: true), ''))
          .map((m) => m.group(1)!)
          .where((t) => t != 'xml')
          .toSet();
      expect(tags.difference(supported), isEmpty, reason: '$name: $tags');
      for (var i = 0; i < 6; i++) {
        for (final kind in ['col', 'icon', 'name', 'clock']) {
          expect(xml, contains('widget_${kind}_$i'), reason: '$name $kind$i');
        }
      }
      // لا نص مواقيت واحد قابل للقصّ كما قبل.
      expect(xml, isNot(contains('widget_today')));
    }
    // التخطيط الحي بلا أرقام مواقيت افتراضية تُعرض كحقيقية.
    for (final name in ['widget_prayer', 'widget_prayer_compact']) {
      final xml = File(
        'android/app/src/main/res/layout/$name.xml',
      ).readAsStringSync();
      expect(RegExp(r'android:text="[^"]*\d+:\d+').hasMatch(xml), isFalse);
    }
  });

  test('معرفات Kotlin وسماواته وأصوله موجودة فعلاً وخفيفة', () {
    final kt = File(
      'android/app/src/main/kotlin/com/arafat/rafiq/'
      'RafiqPrayerWidgetProvider.kt',
    ).readAsStringSync();
    final layout = File(
      'android/app/src/main/res/layout/widget_prayer.xml',
    ).readAsStringSync();
    for (final m in RegExp(r'R\.id\.(\w+)').allMatches(kt)) {
      expect(layout, contains('@+id/${m.group(1)}'), reason: m.group(1));
    }
    var total = 0;
    for (final m in RegExp(r'R\.drawable\.(\w+)').allMatches(kt)) {
      final name = m.group(1)!;
      final exists = [
        'android/app/src/main/res/drawable/$name.xml',
        'android/app/src/main/res/drawable-nodpi/$name.png',
        'android/app/src/main/res/drawable-nodpi/$name.webp',
      ].any((p) => File(p).existsSync());
      expect(exists, isTrue, reason: name);
    }
    for (final f in Directory(
      'android/app/src/main/res/drawable-nodpi',
    ).listSync().whereType<File>()) {
      total += f.lengthSync();
    }
    // 2.0.16: أربع صور فوتوغرافية + أيقونات تحت 700KB إجمالاً.
    expect(total, lessThan(700 * 1024));
    // الصور الأربع والدائرة الزمردية واللوحة العاجية فعلاً في العقد،
    // وظل المسجد وتدرّجات 2.0.15 ذهبا.
    for (final photo in ['dawn', 'day', 'night', 'sunset']) {
      expect(kt, contains('widget_photo_$photo'));
    }
    expect(kt, contains('widget_icon_circle_next'));
    expect(kt, isNot(contains('widget_bg_')));
    expect(layout, contains('widget_photo'));
    expect(layout, contains('widget_panel'));
    expect(layout, isNot(contains('widget_mosque')));
    // اسم القادمة وحده كبيراً، و«الصلاة القادمة» وسم منفصل يفرَّغ
    // في المنتهية/الفجوة فلا قادمة مخمّنة.
    expect(kt, contains('widget_next_label'));
    // بيانات مرحلة 1 وحالاتها لم تُمس.
    expect(kt, contains('widget_days_v2'));
    expect(kt, contains('افتح رفيق لتحديث المواقيت'));
  });
}
