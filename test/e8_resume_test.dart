import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:rafiq/core/notifications/notification_sync.dart';
import 'package:rafiq/features/prayer/prayer_logic.dart';

/// E8: مراقبة الأذونات عند الاستئناف. القاعدة الحاكمة: العودة
/// العادية لا تعيد جدولة شيء أبداً، والتغيّر الحقيقي وحده يزامن.
void main() {
  NotificationPermissionState state({
    bool notifications = true,
    bool exact = true,
    bool dnd = false,
  }) => NotificationPermissionState(
    notifications: notifications,
    exactAlarms: exact,
    dndPolicy: dnd,
  );

  ResumePermissionAction decide(
    NotificationPermissionState? before,
    NotificationPermissionState after, {
    bool bypass = false,
    bool scheduling = true,
  }) => resumePermissionAction(
    before: before,
    after: after,
    bypassDoNotDisturbEnabled: bypass,
    schedulingEnabled: scheduling,
  );

  group('قرار الاستئناف E8', () {
    test('أول لقطة أساس فقط، والعودة العادية لا شيء', () {
      expect(decide(null, state()), ResumePermissionAction.none);
      expect(decide(state(), state()), ResumePermissionAction.none);
      expect(
        decide(state(dnd: true), state(dnd: true), bypass: true),
        ResumePermissionAction.none,
      );
    });

    test('منح المنبه الدقيق وسحبه كلاهما مزامنة', () {
      expect(
        decide(state(exact: false), state()),
        ResumePermissionAction.resync,
      );
      // السحب أخطر: أندرويد قد يلغي الدقيقة، فتقريبية بدل فراغ.
      expect(
        decide(state(), state(exact: false)),
        ResumePermissionAction.resync,
      );
    });

    test('إذن الإشعارات وحده عرض فقط، بلا إعادة جدولة', () {
      expect(
        decide(state(), state(notifications: false)),
        ResumePermissionAction.refreshDisplay,
      );
      expect(
        decide(state(notifications: false), state()),
        ResumePermissionAction.refreshDisplay,
      );
    });

    test('سياسة DND والتجاوز مفعّل: منح قناة ثم مزامنة، سحب مزامنة', () {
      expect(
        decide(state(), state(dnd: true), bypass: true),
        ResumePermissionAction.recreateDndAndResync,
      );
      expect(
        decide(state(dnd: true), state(), bypass: true),
        ResumePermissionAction.resync,
      );
    });

    test('سياسة DND والتجاوز مغلق: لا شيء', () {
      expect(decide(state(), state(dnd: true)), ResumePermissionAction.none);
      expect(decide(state(dnd: true), state()), ResumePermissionAction.none);
    });

    test('تغيّرات مجتمعة: الأقوى يحكم ولا تضيع المزامنة', () {
      expect(
        decide(
          state(notifications: false, exact: false),
          state(dnd: true),
          bypass: true,
        ),
        ResumePermissionAction.recreateDndAndResync,
      );
      expect(
        decide(state(notifications: false), state(exact: false)),
        ResumePermissionAction.resync,
      );
    });

    test('كل شيء متوقف باختيار المستخدم: لا جدولة من الاستئناف', () {
      expect(
        decide(state(), state(exact: false), scheduling: false),
        ResumePermissionAction.none,
      );
      expect(
        decide(state(), state(notifications: false), scheduling: false),
        ResumePermissionAction.refreshDisplay,
      );
    });

    test('محاكاة: عشرون عودة عادية صفر مزامنات، وتغيّر واحد مزامنة واحدة', () {
      var known = state();
      var syncs = 0;
      for (var i = 0; i < 20; i++) {
        final action = decide(known, state());
        if (action == ResumePermissionAction.resync ||
            action == ResumePermissionAction.recreateDndAndResync) {
          syncs++;
        }
        known = state();
      }
      expect(syncs, 0);
      // سحب ثم عودات عادية: مزامنة واحدة فقط عند التغيّر.
      for (final after in [state(exact: false), state(exact: false)]) {
        final action = decide(known, after);
        if (action == ResumePermissionAction.resync) syncs++;
        known = after;
      }
      expect(syncs, 1);
    });
  });

  group('E8 تكميلي: محرك E2 عند سحب/منح الدقيق', () {
    final now = DateTime(2026, 12, 18, 8);
    final plan = [
      for (var d = 0; d < 14; d++)
        for (final h in [5, 12, 15, 17, 18])
          PlannedNotification(
            id: 1000000 + (2500 + d) * 32 + h % 20,
            kind: PlannedNotificationKind.prayerTime,
            when: DateTime(2026, 12, 19 + d, h),
            title: 't',
            body: 'b',
          ),
    ];

    test(
      'سحب الدقيق مع إلغاء النظام له: تقريبية كاملة، والمنح يعيد الدقيقة بلا تكرار',
      () async {
        final fake = _FakeBackend();
        final engine = NotificationSyncEngine(
          backend: fake,
          store: _FakeStore(),
          clock: () => now,
        );
        await engine.sync(plan, bypassDoNotDisturb: false);
        expect(fake.pending.values.every((e) => e), isTrue);
        fake.exact = false;
        fake.pending.clear(); // أندرويد قد يلغي الدقيقة عند السحب
        var r = await engine.sync(plan, bypassDoNotDisturb: false);
        expect(r.exact, isFalse);
        expect(fake.pending.length, plan.length);
        expect(fake.pending.values.every((e) => !e), isTrue);
        fake.exact = true;
        r = await engine.sync(plan, bypassDoNotDisturb: false);
        expect(r.exact, isTrue);
        expect(fake.pending.length, plan.length); // نفس المعرفات: استبدال
        expect(fake.pending.values.every((e) => e), isTrue);
      },
    );

    test(
      'تغيّر إذن أثناء مزامنة جارية: الأحدث يحكم بلا فراغ ولا تكرار',
      () async {
        final fake = _FakeBackend();
        final engine = NotificationSyncEngine(
          backend: fake,
          store: _FakeStore(),
          clock: () => now,
        );
        final gate = Completer<void>();
        fake.gate = gate;
        final first = engine.sync(plan, bypassDoNotDisturb: false);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        fake.exact = false;
        final second = engine.sync(plan, bypassDoNotDisturb: false);
        gate.complete();
        final r = await second;
        await first;
        expect(r.status, NotificationSyncStatus.complete);
        expect(fake.pending.length, plan.length);
        expect(fake.pending.values.every((e) => !e), isTrue);
      },
    );
  });
}

class _FakeBackend implements NotificationBackend {
  bool exact = true;
  Completer<void>? gate;
  final Map<int, bool> pending = {};
  @override
  Future<bool> canScheduleExact() async => exact;
  @override
  Future<bool> schedule(
    PlannedNotification item, {
    required bool exact,
    required bool bypassDoNotDisturb,
  }) async {
    if (gate != null) {
      final g = gate!;
      gate = null;
      await g.future;
    }
    pending[item.id] = exact;
    return true;
  }

  @override
  Future<void> cancel(int id) async => pending.remove(id);
  @override
  Future<Set<int>> pendingIds() async => pending.keys.toSet();
}

class _FakeStore implements NotificationSyncStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String v) async => value = v;
}
