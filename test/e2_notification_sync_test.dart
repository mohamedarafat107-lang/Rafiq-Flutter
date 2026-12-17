import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:rafiq/core/notifications/notification_sync.dart';
import 'package:rafiq/features/prayer/prayer_logic.dart';
import 'package:rafiq/features/prayer/prayer_models.dart';
import 'package:rafiq/shared/models/prayer_time.dart';

/// اختبارات E2: معرفات حتمية ومحرك مزامنة آمن بمحاكاة قتل وتداخل.
/// [آلي]/[محاكاة] فقط — إطلاق الأذان الفعلي اختبار هاتف منفصل.

DayPrayers _day(DateTime date, {int fajrMinute = 9, String city = 'القاهرة'}) {
  DateTime at(int h, int m) => DateTime(date.year, date.month, date.day, h, m);
  return DayPrayers(
    date: DateTime(date.year, date.month, date.day),
    cityLabel: city,
    source: PrayerTimesSource.network,
    prayers: [
      PrayerTime(key: PrayerKey.fajr, time: at(5, fajrMinute)),
      PrayerTime(key: PrayerKey.sunrise, time: at(6, 49)),
      PrayerTime(key: PrayerKey.dhuhr, time: at(11, 54)),
      PrayerTime(key: PrayerKey.asr, time: at(14, 39)),
      PrayerTime(key: PrayerKey.maghrib, time: at(16, 57)),
      PrayerTime(key: PrayerKey.isha, time: at(18, 20)),
    ],
  );
}

List<DayPrayers> _days(
  DateTime start,
  int count, {
  int fajrMinute = 9,
  String city = 'القاهرة',
}) => [
  for (var i = 0; i < count; i++)
    _day(
      DateTime(start.year, start.month, start.day + i),
      fajrMinute: fajrMinute,
      city: city,
    ),
];

PrayerSettings _maxSettings() {
  var settings = const PrayerSettings();
  for (final key in PrayerKey.values) {
    settings = settings.withNotification(
      key,
      const PrayerNotificationSetting(
        enabled: true,
        sound: AdhanSound.fullAdhan,
        preAlertMinutes: 10,
        iqamaEnabled: true,
      ),
    );
  }
  return settings;
}

class _Kill implements Exception {}

/// نظام وهمي: جدولة بمعرف تستبدل القائم كما أندرويد، وحقن قتل/فشل.
class _FakeBackend implements NotificationBackend {
  final Map<int, PlannedNotification> pending = {};
  int scheduleCalls = 0;
  int cancelCalls = 0;
  int? killOnScheduleCall;
  int? killOnCancelCall;
  Set<int> refuseIds = {};
  bool exact = true;
  bool cancelNoop = false;
  Completer<void>? pendingGate;
  bool throwAfterPendingGate = false;

  @override
  Future<bool> canScheduleExact() async => exact;

  @override
  Future<bool> schedule(
    PlannedNotification item, {
    required bool exact,
    required bool bypassDoNotDisturb,
  }) async {
    if (++scheduleCalls == killOnScheduleCall) throw _Kill();
    if (refuseIds.contains(item.id)) return false;
    pending[item.id] = item;
    return true;
  }

  @override
  Future<void> cancel(int id) async {
    if (++cancelCalls == killOnCancelCall) throw _Kill();
    if (cancelNoop) return;
    pending.remove(id);
  }

  @override
  Future<Set<int>> pendingIds() async {
    final gate = pendingGate;
    if (gate != null) {
      pendingGate = null;
      await gate.future;
      if (throwAfterPendingGate) throw _Kill();
    }
    return pending.keys.toSet();
  }
}

class _MemoryStore implements NotificationSyncStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String v) async => value = v;
}

void main() {
  final now = DateTime(2026, 12, 17, 4);

  List<PlannedNotification> plan({
    PrayerSettings? settings,
    int fajrMinute = 9,
    String city = 'القاهرة',
    DateTime? at,
  }) => buildNotificationPlan(
    days: _days(DateTime(2026, 12, 17), 15, fajrMinute: fajrMinute, city: city),
    settings: settings ?? _maxSettings(),
    azkar: const AzkarReminderPlan(morningEnabled: true, eveningEnabled: true),
    now: at ?? now,
  );

  NotificationSyncEngine engine(_FakeBackend b, _MemoryStore s) =>
      NotificationSyncEngine(backend: b, store: s, clock: () => now);

  group('معرفات حتمية [آلي]', () {
    test('كامل الأفق وكل العائلات بلا تصادم، وخارج النطاق القديم', () {
      final p = plan();
      expect(p.map((e) => e.id).toSet().length, p.length);
      expect(p.every((e) => isDeterministicNotificationId(e.id)), isTrue);
      expect(p.every((e) => e.id != 9999), isTrue);
    });
    test('سنة كاملة كل الخانات بلا تصادم واحد', () {
      final ids = <int>{};
      var count = 0;
      for (var d = 0; d < 366; d++) {
        final date = DateTime(2028, 1, 1 + d);
        for (final key in PrayerKey.values) {
          for (final kind in [
            PlannedNotificationKind.preAlert,
            PlannedNotificationKind.prayerTime,
            PlannedNotificationKind.iqama,
          ]) {
            ids.add(
              deterministicNotificationId(
                anchorDate: date,
                kind: kind,
                prayerKey: key,
              ),
            );
            count++;
          }
        }
        for (final kind in [
          PlannedNotificationKind.azkarMorning,
          PlannedNotificationKind.azkarEvening,
        ]) {
          ids.add(deterministicNotificationId(anchorDate: date, kind: kind));
          count++;
        }
      }
      expect(ids.length, count);
    });
    test('تغيير مدينة/موعد/طريقة لا يبدّل معرف نفس الصلاة', () {
      final a = plan();
      final b = plan(fajrMinute: 25, city: 'الإسكندرية');
      int fajrId(List<PlannedNotification> p) => p
          .firstWhere(
            (e) =>
                e.prayerKey == PrayerKey.fajr &&
                e.kind == PlannedNotificationKind.prayerTime,
          )
          .id;
      expect(fajrId(b), fajrId(a));
    });
    test('تعطيل صلاة لا يزحزح معرفات الباقين', () {
      final a = plan();
      final b = plan(
        settings: _maxSettings().withNotification(
          PrayerKey.fajr,
          const PrayerNotificationSetting(
            enabled: false,
            sound: AdhanSound.fullAdhan,
          ),
        ),
      );
      final aIds = a.map((e) => e.id).toSet();
      expect(b.every((e) => aIds.contains(e.id)), isTrue);
    });
    test('حدود سنة: 31 ديسمبر و1 يناير متجاوران بلا تداخل', () {
      final dec = deterministicNotificationId(
        anchorDate: DateTime(2026, 12, 31),
        kind: PlannedNotificationKind.azkarEvening,
      );
      final jan = deterministicNotificationId(
        anchorDate: DateTime(2027),
        kind: PlannedNotificationKind.preAlert,
        prayerKey: PrayerKey.fajr,
      );
      expect(jan, greaterThan(dec));
    });
  });

  group('محرك المزامنة [محاكاة]', () {
    test('مزامنة كاملة: المعلقة تطابق الهدف تماماً وعلامة اكتمال', () async {
      final b = _FakeBackend();
      final s = _MemoryStore();
      final p = plan();
      final out = await engine(b, s).sync(p, bypassDoNotDisturb: false);
      expect(out.status, NotificationSyncStatus.complete);
      expect(out.scheduled, p.length);
      expect(b.pending.keys.toSet(), p.map((e) => e.id).toSet());
      expect(s.value, contains('"status":"complete"'));
    });

    test('إعادة مزامنة نفس الخطة لا تكرر ولا تلغي شيئاً', () async {
      final b = _FakeBackend();
      final e = engine(b, _MemoryStore());
      final p = plan();
      await e.sync(p, bypassDoNotDisturb: false);
      final out = await e.sync(p, bypassDoNotDisturb: false);
      expect(b.pending.length, p.length);
      expect(out.cancelledSurplus, 0);
    });

    test('تغيير موعد يستبدل بمعرفه، وتعطيل الكل ثم تفعيل بعضه', () async {
      final b = _FakeBackend();
      final e = engine(b, _MemoryStore());
      await e.sync(plan(), bypassDoNotDisturb: false);
      final moved = plan(fajrMinute: 25);
      await e.sync(moved, bypassDoNotDisturb: false);
      expect(b.pending.length, moved.length);
      expect(
        b.pending.values
            .firstWhere(
              (x) =>
                  x.prayerKey == PrayerKey.fajr &&
                  x.kind == PlannedNotificationKind.prayerTime,
            )
            .when
            .minute,
        25,
      );
      await e.sync(const [], bypassDoNotDisturb: false);
      expect(b.pending, isEmpty);
      final some = plan(settings: const PrayerSettings());
      await e.sync(some, bypassDoNotDisturb: false);
      expect(b.pending.keys.toSet(), some.map((x) => x.id).toSet());
    });

    test('تحديث فوق v2.0.8: معرفات قديمة تُلغى بعد إثبات الجديد', () async {
      final b = _FakeBackend();
      for (var id = 100; id <= 384; id++) {
        b.pending[id] = PlannedNotification(
          id: id,
          kind: PlannedNotificationKind.prayerTime,
          when: now.add(const Duration(days: 1)),
          title: 'قديم',
          body: '',
        );
      }
      b.pending[9999] = PlannedNotification(
        id: 9999,
        kind: PlannedNotificationKind.prayerTime,
        when: now.add(const Duration(days: 1)),
        title: 'اختبار',
        body: '',
      );
      final p = plan();
      await engine(b, _MemoryStore()).sync(p, bypassDoNotDisturb: false);
      expect(b.pending.keys.where(isLegacyNotificationId), isEmpty);
      expect(b.pending.containsKey(9999), isTrue);
      expect(
        b.pending.keys.where(isDeterministicNotificationId).toSet(),
        p.map((e) => e.id).toSet(),
      );
    });

    test(
      'قتل أثناء الجدولة: لا علامة اكتمال، والفتح التالي يطابق الهدف',
      () async {
        final b = _FakeBackend();
        final s = _MemoryStore();
        final p = plan();
        await engine(b, s).sync(
          plan(settings: const PrayerSettings()),
          bypassDoNotDisturb: false,
        );
        final before = b.pending.length;
        b.killOnScheduleCall = b.scheduleCalls + 10;
        await expectLater(
          engine(b, s).sync(p, bypassDoNotDisturb: false),
          throwsA(isA<_Kill>()),
        );
        expect(s.value, contains('"status":"running"'));
        // القديم لم يُلغَ قبل بديله: لا فراغ أذان بعد القتل.
        expect(b.pending.length, greaterThanOrEqualTo(before));
        b.killOnScheduleCall = null;
        final out = await engine(b, s).sync(p, bypassDoNotDisturb: false);
        expect(out.status, NotificationSyncStatus.complete);
        expect(b.pending.keys.toSet(), p.map((e) => e.id).toSet());
      },
    );

    test('قتل أثناء إلغاء الزائد: إعادة الفتح تكمل بلا تكرار', () async {
      final b = _FakeBackend();
      final s = _MemoryStore();
      await engine(b, s).sync(plan(), bypassDoNotDisturb: false);
      final smaller = plan(settings: const PrayerSettings());
      b.killOnCancelCall = b.cancelCalls + 3;
      await expectLater(
        engine(b, s).sync(smaller, bypassDoNotDisturb: false),
        throwsA(isA<_Kill>()),
      );
      expect(s.value, contains('"status":"running"'));
      b.killOnCancelCall = null;
      await engine(b, s).sync(smaller, bypassDoNotDisturb: false);
      expect(b.pending.keys.toSet(), smaller.map((e) => e.id).toSet());
    });

    test('نقص مثبت بعد محاولة ثانية: لا إلغاء زائد ولا اكتمال كاذب', () async {
      final b = _FakeBackend();
      final s = _MemoryStore();
      final e = engine(b, s);
      await e.sync(plan(), bypassDoNotDisturb: false);
      final smaller = plan(settings: const PrayerSettings());
      b.refuseIds = {smaller.first.id};
      b.pending.remove(smaller.first.id);
      final out = await e.sync(smaller, bypassDoNotDisturb: false);
      expect(out.status, NotificationSyncStatus.incomplete);
      expect(out.missingIds, [smaller.first.id]);
      expect(out.cancelledSurplus, 0);
      expect(s.value, contains('"status":"incomplete"'));
    });

    test('مزامنتان متزامنتان: الأحدث يفوز والكل يستلم نتيجته', () async {
      final b = _FakeBackend();
      final e = engine(b, _MemoryStore());
      final first = e.sync(plan(), bypassDoNotDisturb: false);
      final latest = plan(fajrMinute: 25, city: 'الإسكندرية');
      final second = e.sync(latest, bypassDoNotDisturb: false);
      final results = await Future.wait([first, second]);
      expect(b.pending.keys.toSet(), latest.map((x) => x.id).toSet());
      expect(results[0].generation, results[1].generation);
      expect(results[1].status, NotificationSyncStatus.complete);
    });

    test('نطاق المعرفات: سنة 9999 داخل int32 أندرويد بهامش ضخم', () {
      final far = deterministicNotificationId(
        anchorDate: DateTime(9999, 12, 31),
        kind: PlannedNotificationKind.azkarEvening,
      );
      expect(far, 94268307);
      expect(far, lessThan(2147483647));
    });

    test(
      'فشل نظامي في خطة أثناء انتظارها لا يبتلع طلباً أحدث وصل خلالها',
      () async {
        final b = _FakeBackend();
        final e = engine(b, _MemoryStore());
        b.pendingGate = Completer<void>();
        final gate = b.pendingGate!;
        b.throwAfterPendingGate = true;
        final first = e.sync(plan(), bypassDoNotDisturb: false);
        await Future<void>.delayed(const Duration(milliseconds: 10));
        final latest = plan(fajrMinute: 25, city: 'الإسكندرية');
        final second = e.sync(latest, bypassDoNotDisturb: false);
        await Future<void>.delayed(const Duration(milliseconds: 10));
        gate.complete();
        final results = await Future.wait([first, second]);
        expect(results[1].status, NotificationSyncStatus.complete);
        expect(b.pending.keys.toSet(), latest.map((x) => x.id).toSet());
      },
    );

    test(
      'إلغاء قديم لا يزيل فعلياً: لا علم تنظيف ولا اكتمال، والتالية تعيد',
      () async {
        final b = _FakeBackend()..cancelNoop = true;
        final s = _MemoryStore();
        b.pending[100] = PlannedNotification(
          id: 100,
          kind: PlannedNotificationKind.prayerTime,
          when: now.add(const Duration(days: 1)),
          title: 'قديم',
          body: '',
        );
        final p = plan();
        final out = await engine(b, s).sync(p, bypassDoNotDisturb: false);
        expect(out.status, NotificationSyncStatus.incomplete);
        expect(s.value, contains('"legacyCleaned":false'));
        b.cancelNoop = false;
        final retry = await engine(b, s).sync(p, bypassDoNotDisturb: false);
        expect(retry.status, NotificationSyncStatus.complete);
        expect(b.pending.keys.where(isLegacyNotificationId), isEmpty);
      },
    );

    test('بصمة: نفس الخطة نفس البصمة، وأي موعد مختلف يغيّرها', () {
      expect(
        notificationPlanFingerprint(plan(), bypassDoNotDisturb: false),
        notificationPlanFingerprint(plan(), bypassDoNotDisturb: false),
      );
      expect(
        notificationPlanFingerprint(plan(), bypassDoNotDisturb: false),
        isNot(
          notificationPlanFingerprint(
            plan(fajrMinute: 25),
            bypassDoNotDisturb: false,
          ),
        ),
      );
    });
  });
}
