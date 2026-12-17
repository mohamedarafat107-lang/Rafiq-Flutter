import 'dart:async';
import 'dart:convert';

import '../../features/prayer/prayer_logic.dart';

/// محرك مزامنة الإشعارات الآمن (موجة 1 — E2 فقط).
///
/// المشكلة قبل E2: إلغاء كل المجدول ثم جدولة تسلسلية حتى ~285 إشعاراً
/// بلا قفل ولا جيل ولا تحقق، وبمعرفات تسلسلية تتبدل كل خطة. قتل أو
/// تداخل منتصف العملية يترك أذاناً ناقصاً أو خليطاً حتى الفتح التالي.
///
/// التصميم المعتمد هنا:
/// 1. تسلسل كامل للمزامنات (mutex) مع رقم جيل: طلب أحدث يُبطل الأقدم
///    الجاري عند أول حد مرحلة، فلا تتداخل خطتان ولا يفوز قديم.
/// 2. حالة دائمة قبل البدء: جيل + بصمة هدف + «جارية»، وعلامة اكتمال
///    في النهاية فقط. فتح التطبيق يزامن الخطة الحالية أصلاً، فحالة
///    «جارية» متبقية من قتل تعني إعادة بناء آمنة التكرار (idempotent).
/// 3. معرفات حتمية (انظر deterministicNotificationId): إعادة جدولة
///    نفس الإشعار تستبدله في النظام بدل تكراره.
/// 4. الترتيب ملزم: جدولة الجديد أولاً، ثم تحقق فعلي من مجموعة
///    الإشعارات المعلقة مقابل المستهدف (نجاح استدعاء الجدولة ليس
///    دليل تسجيل)، ثم إلغاء الزائد فقط. إن نقص مستهدف مستقبلي بعد
///    محاولة ثانية لا يُلغى زائد ولا تُكتب علامة اكتمال، فلا نفقد
///    أذاناً قديماً مقابل جديد لم يُثبت.
/// 5. أول مزامنة بعد التحديث فوق v2.0.8 تلغي معرفات النظام القديم
///    التسلسلية صراحة بعد إثبات الجديد، بعلم دائم لا يُكتب قبل تمامها.
///
/// حدود صريحة: لا تعافٍ أثناء البقاء مغلقاً بعد قتل منتصف مزامنة حتى
/// الفتح التالي (يُخفَّف بالترتيب الآمن لا يُلغى)، ولا واجهة عامة
/// لتعداد منبهات AlarmManager من داخل التطبيق — التحقق من المعلقة
/// عبر الحزمة + السجل الداخلي هنا + اختبار إطلاق هاتفي.

/// واجهة النظام الفعلية؛ التنفيذ الحقيقي فوق flutter_local_notifications
/// في notification_service.dart، والاختبارات تحقن بديلاً في الذاكرة.
abstract interface class NotificationBackend {
  Future<bool> canScheduleExact();

  /// جدولة إشعار واحد؛ false عند فشل الإشعار وحده لا انهيار العملية.
  Future<bool> schedule(
    PlannedNotification item, {
    required bool exact,
    required bool bypassDoNotDisturb,
  });

  Future<void> cancel(int id);

  /// معرفات الإشعارات المعلقة فعلاً في النظام الآن.
  Future<Set<int>> pendingIds();
}

/// تخزين حالة المزامنة الدائمة (SharedPreferences في التنفيذ الحقيقي).
abstract interface class NotificationSyncStore {
  Future<String?> read();
  Future<void> write(String value);
}

enum NotificationSyncStatus { running, complete, incomplete }

class NotificationSyncOutcome {
  const NotificationSyncOutcome({
    required this.scheduled,
    required this.exact,
    required this.generation,
    required this.status,
    required this.missingIds,
    required this.cancelledSurplus,
  });

  /// مستهدفات مثبتة في مجموعة المعلقة بعد التحقق، لا عدد استدعاءات.
  final int scheduled;
  final bool exact;
  final int generation;
  final NotificationSyncStatus status;

  /// مستهدفات مستقبلية لم تثبت في المعلقة رغم محاولة ثانية.
  final List<int> missingIds;
  final int cancelledSurplus;
}

/// بصمة مستقرة لخطة كاملة (FNV-1a 32-بت؛ تشخيص وحالة، لا أمان).
String notificationPlanFingerprint(
  List<PlannedNotification> plan, {
  required bool bypassDoNotDisturb,
}) {
  var hash = 0x811c9dc5;
  void mix(String text) {
    for (final unit in utf8.encode(text)) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
  }

  mix('dnd=$bypassDoNotDisturb;');
  final sorted = [...plan]..sort((a, b) => a.id.compareTo(b.id));
  for (final item in sorted) {
    mix(
      '${item.id}|${item.when.millisecondsSinceEpoch}|${item.kind.name}|'
      '${item.sound.name}|${item.title}|${item.body};',
    );
  }
  return hash.toRadixString(16).padLeft(8, '0');
}

class _SyncRequest {
  const _SyncRequest(this.generation, this.plan, this.bypassDoNotDisturb);
  final int generation;
  final List<PlannedNotification> plan;
  final bool bypassDoNotDisturb;
}

class NotificationSyncEngine {
  NotificationSyncEngine({
    required this.backend,
    required this.store,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final NotificationBackend backend;
  final NotificationSyncStore store;
  final DateTime Function() _clock;

  int _requestedGeneration = 0;
  Future<void>? _loadFuture;
  bool _legacyCleaned = false;
  _SyncRequest? _latest;
  Future<NotificationSyncOutcome>? _loop;

  /// طلب مزامنة خطة. الطلبات المتزامنة لا تتداخل: الأحدث يفوز، وكل
  /// المنتظرين يستلمون نتيجة آخر خطة نُفذت فعلاً لا نتيجة خطة أُبطلت.
  Future<NotificationSyncOutcome> sync(
    List<PlannedNotification> plan, {
    required bool bypassDoNotDisturb,
  }) async {
    await _loadPersistedOnce();
    _latest = _SyncRequest(++_requestedGeneration, plan, bypassDoNotDisturb);
    return _loop ??= _runLoop();
  }

  // مستقبل واحد مشترك: طلبان متزامنان لا يعكسان ترتيب الأجيال.
  Future<void> _loadPersistedOnce() => _loadFuture ??= _loadPersisted();

  Future<void> _loadPersisted() async {
    try {
      final raw = await store.read();
      if (raw == null) return;
      final map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      _requestedGeneration = (map['generation'] as num?)?.toInt() ?? 0;
      _legacyCleaned = map['legacyCleaned'] == true;
    } catch (_) {
      // حالة تالفة: نبدأ من صفر ونعيد بناء الخطة الحالية كاملة؛
      // المعرفات الحتمية تجعل إعادة البناء آمنة التكرار.
    }
  }

  Future<NotificationSyncOutcome> _runLoop() async {
    late NotificationSyncOutcome outcome;
    try {
      while (_latest != null) {
        final request = _latest!;
        _latest = null;
        try {
          outcome = await _runOnce(request);
        } catch (_) {
          // فشل نظامي في خطة تجاوزها طلب أحدث أثناء انتظارها لا يبتلع
          // الأحدث: الحلقة تكمل به. بلا طلب أحدث يصل الخطأ للمستدعي
          // كما هو، ولا علامة اكتمال كاذبة.
          if (_latest == null) rethrow;
        }
        // إن وصل طلب أحدث أثناء التشغيل، الحلقة تنفذه قبل أي نتيجة.
      }
      return outcome;
    } finally {
      // تصفير متزامن مع الخروج نفسه لا في whenComplete لاحق، فلا تعتمد
      // صحة طلب يصل عند حد الانتهاء على ترتيب microtasks.
      _loop = null;
    }
  }

  bool _superseded(int generation) => generation < _requestedGeneration;

  Future<void> _persist({
    required int generation,
    required String fingerprint,
    required NotificationSyncStatus status,
    required int targetCount,
  }) async {
    try {
      await store.write(
        jsonEncode({
          'generation': generation,
          'fingerprint': fingerprint,
          'status': status.name,
          'targetCount': targetCount,
          'legacyCleaned': _legacyCleaned,
          'updatedAt': _clock().toIso8601String(),
        }),
      );
    } catch (_) {
      // فشل كتابة الحالة لا يوقف جدولة الأذان؛ المزامنة التالية تعيد
      // البناء الآمن نفسه لأن المعرفات حتمية والتحقق من النظام فعلي.
    }
  }

  Future<NotificationSyncOutcome> _runOnce(_SyncRequest request) async {
    final fingerprint = notificationPlanFingerprint(
      request.plan,
      bypassDoNotDisturb: request.bypassDoNotDisturb,
    );
    final target = <int, PlannedNotification>{
      for (final item in request.plan) item.id: item,
    };
    await _persist(
      generation: request.generation,
      fingerprint: fingerprint,
      status: NotificationSyncStatus.running,
      targetCount: target.length,
    );
    final exact = await backend.canScheduleExact();

    NotificationSyncOutcome outcome(
      NotificationSyncStatus status, {
      int scheduled = 0,
      List<int> missing = const [],
      int cancelled = 0,
    }) => NotificationSyncOutcome(
      scheduled: scheduled,
      exact: exact,
      generation: request.generation,
      status: status,
      missingIds: missing,
      cancelledSurplus: cancelled,
    );

    // 1) جدولة الجديد أولاً. القديم يبقى حتى يثبت بديله.
    for (final item in request.plan) {
      if (_superseded(request.generation)) {
        return outcome(NotificationSyncStatus.running);
      }
      if (!item.when.isAfter(_clock())) continue;
      await backend.schedule(
        item,
        exact: exact,
        bypassDoNotDisturb: request.bypassDoNotDisturb,
      );
    }
    if (_superseded(request.generation)) {
      return outcome(NotificationSyncStatus.running);
    }

    // 2) تحقق فعلي من المعلقة، ومحاولة ثانية للناقص المستقبلي فقط.
    var pending = await backend.pendingIds();
    List<int> missing() => [
      for (final item in target.values)
        if (item.when.isAfter(_clock()) && !pending.contains(item.id)) item.id,
    ];
    var missingIds = missing();
    if (missingIds.isNotEmpty) {
      for (final id in missingIds) {
        if (_superseded(request.generation)) {
          return outcome(NotificationSyncStatus.running);
        }
        await backend.schedule(
          target[id]!,
          exact: exact,
          bypassDoNotDisturb: request.bypassDoNotDisturb,
        );
      }
      pending = await backend.pendingIds();
      missingIds = missing();
    }
    final verified = target.keys.where(pending.contains).length;
    if (_superseded(request.generation)) {
      return outcome(NotificationSyncStatus.running, scheduled: verified);
    }
    if (missingIds.isNotEmpty) {
      // لا إلغاء زائد ولا علامة اكتمال: الحالة تبقى غير مكتملة
      // والمزامنة التالية (فتح/تغيير) تعيد المحاولة من النظام فعلياً.
      await _persist(
        generation: request.generation,
        fingerprint: fingerprint,
        status: NotificationSyncStatus.incomplete,
        targetCount: target.length,
      );
      return outcome(
        NotificationSyncStatus.incomplete,
        scheduled: verified,
        missing: missingIds,
      );
    }

    // 3) إلغاء الزائد فقط: معرفاتنا الحتمية خارج الهدف، ومعرفات ما
    // قبل E2 في أول مزامنة مثبتة بعد التحديث. معرفات غريبة (اختبار
    // فوري 9999 مثلاً) لا تُمسّ.
    var cancelled = 0;
    for (final id in pending) {
      if (_superseded(request.generation)) {
        return outcome(
          NotificationSyncStatus.running,
          scheduled: verified,
          cancelled: cancelled,
        );
      }
      final surplus =
          isDeterministicNotificationId(id) && !target.containsKey(id);
      final legacy = !_legacyCleaned && isLegacyNotificationId(id);
      if (surplus || legacy) {
        await backend.cancel(id);
        cancelled++;
      }
    }
    if (_superseded(request.generation)) {
      return outcome(
        NotificationSyncStatus.running,
        scheduled: verified,
        cancelled: cancelled,
      );
    }
    if (!_legacyCleaned) {
      // نجاح استدعاء الإلغاء ليس دليل زوال: العلم الدائم لا يُكتب إلا
      // بعد قراءة المعلقة ثانية وخلوها من معرفات ما قبل E2، وإلا بقي
      // كاذباً وأعادت المزامنة التالية المحاولة بدل شبح دائم.
      final after = await backend.pendingIds();
      if (after.any(isLegacyNotificationId)) {
        await _persist(
          generation: request.generation,
          fingerprint: fingerprint,
          status: NotificationSyncStatus.incomplete,
          targetCount: target.length,
        );
        return outcome(
          NotificationSyncStatus.incomplete,
          scheduled: verified,
          cancelled: cancelled,
        );
      }
      _legacyCleaned = true;
    }
    await _persist(
      generation: request.generation,
      fingerprint: fingerprint,
      status: NotificationSyncStatus.complete,
      targetCount: target.length,
    );
    return outcome(
      NotificationSyncStatus.complete,
      scheduled: verified,
      cancelled: cancelled,
    );
  }
}
