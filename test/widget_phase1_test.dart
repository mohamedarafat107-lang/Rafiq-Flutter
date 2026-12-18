import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rafiq/core/notifications/widget_service.dart';
import 'package:rafiq/features/prayer/prayer_logic.dart';
import 'package:rafiq/features/prayer/prayer_models.dart';
import 'package:rafiq/shared/models/prayer_time.dart';

DayPrayers day(DateTime d, {int fajrMinute = 17}) => DayPrayers(
  date: DateTime(d.year, d.month, d.day),
  cityLabel: 'البحيرة - دمنهور',
  source: PrayerTimesSource.network,
  hijriLabel: 'هجري ${d.day}',
  prayers: [
    PrayerTime(key: PrayerKey.fajr, time: DateTime(d.year, d.month, d.day, 5, fajrMinute)),
    PrayerTime(key: PrayerKey.sunrise, time: DateTime(d.year, d.month, d.day, 6, 50)),
    PrayerTime(key: PrayerKey.dhuhr, time: DateTime(d.year, d.month, d.day, 11, 55)),
    PrayerTime(key: PrayerKey.asr, time: DateTime(d.year, d.month, d.day, 14, 41)),
    PrayerTime(key: PrayerKey.maghrib, time: DateTime(d.year, d.month, d.day, 16, 59)),
    PrayerTime(key: PrayerKey.isha, time: DateTime(d.year, d.month, d.day, 18, 23)),
  ],
);

void main() {
  final start = DateTime(2026, 12, 18, 12);
  List<DayPrayers> days(int n, [DateTime? from]) => [
    for (var i = 0; i < n; i++)
      day((from ?? start).add(Duration(days: i)), fajrMinute: 17 + i % 10),
  ];

  test('14 يوماً قادمة بتاريخ فعلي لكل مجموعة وعبور سنة', () {
    final raw = buildWidgetDaysV2(days: days(15), now: start);
    final decoded = jsonDecode(raw) as Map;
    expect((decoded['days'] as List).length, 15);
    expect((decoded['days'] as List).last['date'], '2027-01-01');
    // ترتيب معكوس لا يغير اختيار اليوم: التاريخ هو المفتاح.
    final reversed = buildWidgetDaysV2(days: days(15).reversed.toList(), now: start);
    expect(resolveWidgetDaysV2(reversed, DateTime(2026, 12, 25, 9)).date, '2026-12-25');
  });

  test('منتصف الليل دون فتح: اليوم الجديد وهجريه وفجره', () {
    final raw = buildWidgetDaysV2(days: days(15), now: start);
    final before = resolveWidgetDaysV2(raw, DateTime(2026, 12, 18, 23, 59));
    final after = resolveWidgetDaysV2(raw, DateTime(2026, 12, 19, 0, 1));
    expect(before.date, '2026-12-18');
    expect(after.date, '2026-12-19');
    expect(after.hijri, 'هجري 19');
    expect(after.nextName, 'الفجر');
    expect(after.todayLines, isNot(before.todayLines));
  });

  test('يومان فقط ثم انتهاء بلا مواقيت سابق', () {
    final raw = buildWidgetDaysV2(days: days(2), now: start);
    expect(resolveWidgetDaysV2(raw, DateTime(2026, 12, 19, 9)).state,
        WidgetDataState.valid);
    final expired = resolveWidgetDaysV2(raw, DateTime(2026, 12, 20, 9));
    expect(expired.state, WidgetDataState.expired);
    expect(expired.todayLines, isEmpty);
    expect(expired.nextName, isNull);
  });

  test('قديمة موسومة بعد 3 أيام لكن اليوم مغطى، ومنتهية بعد الأفق', () {
    final raw = buildWidgetDaysV2(days: days(15), now: start);
    expect(resolveWidgetDaysV2(raw, DateTime(2026, 12, 21, 12)).state,
        WidgetDataState.valid);
    final stale = resolveWidgetDaysV2(raw, DateTime(2026, 12, 22, 12));
    expect(stale.state, WidgetDataState.staleUsable);
    expect(stale.todayLines, isNotEmpty);
    expect(resolveWidgetDaysV2(raw, DateTime(2027, 1, 2)).state,
        WidgetDataState.expired);
  });

  test('تالف/ناقص/مفقود لا يُخمَّن، وفشل تحديث لا يمحو صالحاً', () {
    expect(resolveWidgetDaysV2(null, start).state, WidgetDataState.expired);
    expect(resolveWidgetDaysV2('not json', start).state, WidgetDataState.expired);
    final raw = buildWidgetDaysV2(days: days(15), now: start);
    final map = jsonDecode(raw) as Map;
    ((map['days'] as List).first['prayers'] as List).removeLast();
    expect(resolveWidgetDaysV2(jsonEncode(map), start).state,
        WidgetDataState.expired);
    // مسار E5: تجريبي = keepExisting، فالبيانات الصالحة تبقى كما هي.
    expect(
      prayerSyncAction(
        source: PrayerTimesSource.demo,
        notificationsEnabled: true,
        azkarMorningEnabled: true,
        azkarEveningEnabled: true,
      ),
      PrayerSyncAction.keepExisting,
    );
    expect(resolveWidgetDaysV2(raw, start).state, WidgetDataState.valid);
  });

  test('بعد عشاء آخر يوم: مواقيت اليوم بلا قادمة مخترعة', () {
    final raw = buildWidgetDaysV2(days: days(2), now: start);
    final r = resolveWidgetDaysV2(raw, DateTime(2026, 12, 19, 20));
    expect(r.todayLines, isNotEmpty);
    expect(r.nextName, isNull);
  });

  test('حارس الجيل: قديم لا يكتب فوق أحدث ولا تداخل مفاتيح', () async {
    final seq = WidgetUpdateSequencer();
    final old = seq.nextGeneration();
    final newer = seq.nextGeneration();
    final log = <String>[];
    // الأحدث وصل وكتب أولاً، ثم القديم: يُسقط كلياً.
    expect(await seq.run(newer, () async => log.add('new')), isTrue);
    expect(await seq.run(old, () async => log.add('old')), isFalse);
    expect(log, ['new']);

    // قديم منتظر خلف كتابة جارية ووصل أحدث: يُتخطى قبل البدء،
    // والكتابات مسلسلة فلا مفاتيح متداخلة.
    final seq2 = WidgetUpdateSequencer();
    final g1 = seq2.nextGeneration();
    final g2 = seq2.nextGeneration();
    final g3 = seq2.nextGeneration();
    final gate = Completer<void>();
    final order = <String>[];
    final f1 = seq2.run(g1, () async {
      order.add('1a');
      await gate.future;
      order.add('1b');
    });
    await Future<void>.delayed(Duration.zero); // بدأت 1 فعلاً
    final f2 = seq2.run(g2, () async => order.add('2'));
    final f3 = seq2.run(g3, () async => order.add('3'));
    gate.complete();
    expect(await f1, isTrue);
    expect(await f2, isFalse);
    expect(await f3, isTrue);
    expect(order, ['1a', '1b', '3']);
  });

  test('فجوة غد تالف/غائب: لا بعد غد كقادمة، واليوم يبقى', () {
    final raw = buildWidgetDaysV2(days: days(15), now: start);
    final map = jsonDecode(raw) as Map;
    (map['days'] as List).removeWhere((d) => d['date'] == '2026-12-19');
    final afterIsha = DateTime(2026, 12, 18, 20);
    final r = resolveWidgetDaysV2(jsonEncode(map), afterIsha);
    expect(r.todayLines, isNotEmpty);
    expect(r.nextName, isNull);
    // غد سليم: فجره هو القادمة كما يجب.
    expect(resolveWidgetDaysV2(raw, afterIsha).nextName, 'الفجر');
    // تالف لا غائب فقط.
    final map2 = jsonDecode(raw) as Map;
    ((map2['days'] as List)[1]['prayers'] as List).removeLast();
    expect(resolveWidgetDaysV2(jsonEncode(map2), afterIsha).nextName, isNull);
  });

  test('تغيّر منطقة بعد المزامنة ينتهي بصدق، ومزامنة أحدث تعيد', () {
    final raw = buildWidgetDaysV2(days: days(15), now: start);
    final changed = start.millisecondsSinceEpoch + 1000;
    expect(resolveWidgetDaysV2(raw, start, timezoneChangedAt: changed).state,
        WidgetDataState.expired);
    final resynced = buildWidgetDaysV2(
        days: days(15), now: start.add(const Duration(hours: 1)));
    expect(
        resolveWidgetDaysV2(resynced, start.add(const Duration(hours: 1)),
                timezoneChangedAt: changed)
            .state,
        WidgetDataState.valid);
    // وسم التحديث بداخل v2 نفسه.
    expect(resolveWidgetDaysV2(raw, start).updated, contains('آخر تحديث'));
  });
}
