import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rafiq/core/storage/protected_record_store.dart';
import 'package:rafiq/core/utils/load_gate.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// مخزن السجلات الجديدة المحمي (خانتا A/B + مؤشر التزام).
///
/// المظاريف المزروعة هنا مبنية بتكرار مستقل لمواصفة الصيغة
/// (CRC-32 على الحقول الأربعة بترتيبها الثابت)، لا باستدعاء دوال
/// المخزن الخاصة: تغيير الصيغة صامتاً يُفشل هذه الاختبارات قصداً.
///
/// حدّ معلَن: shared_preferences وهمية في الذاكرة، و«نسخة مخزن
/// جديدة» محاكاة إعادة تشغيل لا قرص حقيقي. لا اختبار هنا يثبت
/// fsync ولا قتل عملية على الهاتف ولا انقطاع طاقة؛ يثبت منطق
/// الخانات والمؤشر والرفض على حالات القرص كما قد يتركها القتل.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const key = 'test_record';
  const slotA = 'test_record.slot_a';
  const slotB = 'test_record.slot_b';
  const pointer = 'test_record.pointer';
  final fixedNow = DateTime.utc(2026, 12, 20, 19, 30);

  Future<SharedPreferences> seed(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(values);
    return SharedPreferences.getInstance();
  }

  ProtectedRecordStore store({
    int schemaVersion = 1,
    ProtectedRecordValidator? validate,
    ProtectedRecordMigrator? migrate,
    PrefsLoader? prefsLoader,
    String recordKey = key,
  }) =>
      ProtectedRecordStore(
        recordKey: recordKey,
        currentSchemaVersion: schemaVersion,
        validate: validate,
        migrate: migrate,
        prefsLoader: prefsLoader,
        clock: () => fixedNow,
      );

  // نطاق ختمة مصطنع للاختبار وحده: صفحة مصحف ممكنة فقط.
  bool pageInRange(Map<String, dynamic> data) {
    final page = data['page'];
    return page is int && page >= 0 && page <= 604;
  }

  Map<String, Object?> rawOf(SharedPreferences prefs) => {
        slotA: prefs.get(slotA),
        slotB: prefs.get(slotB),
        pointer: prefs.get(pointer),
      };

  group('أول تشغيل وذهاب/عودة', () {
    test('[آلي] لا مفاتيح: تحميل ناجح بـnull، والتحميل نفسه لا يكتب', () async {
      final prefs = await seed({});
      final s = store();
      expect(await s.load(), isNull);
      expect(s.loadSucceeded, isTrue);
      expect(s.current, isNull);
      expect(rawOf(prefs), {slotA: null, slotB: null, pointer: null});
    });

    test('[آلي] مؤشر وحيد بلا خانات فارغ، فلا بيانات يدهسها الحفظ', () async {
      await seed({pointer: 'b'});
      final s = store();
      expect(await s.load(), isNull);
      expect((await s.save({'page': 3})).generation, 1);
    });

    test('[آلي] ذهاب/عودة: عربي ومتداخل وكسر ومنطقي وقائمة وnull', () async {
      final prefs = await seed({});
      final data = {
        'page': 255,
        'label': 'ختمة رمضان',
        'ratio': 0.5,
        'done': false,
        'days': [1, 2, 3],
        'note': null,
        'nested': {'juz': 13, 'surah': 'البقرة'},
      };
      final s = store();
      await s.load();
      final saved = await s.save(data);
      expect(saved.generation, 1);
      expect(saved.schemaVersion, 1);
      expect(saved.savedAt, fixedNow);
      expect(saved.recovered, isFalse);
      expect(saved.migratedFromVersion, isNull);
      expect(prefs.get(pointer), 'a');

      final reopened = await store().load();
      expect(reopened!.data, data);
      expect(reopened.generation, 1);
      expect(reopened.savedAt, fixedNow);
      expect(reopened.recovered, isFalse);
    });

    test('[آلي] الحفظات تتناوب الخانات ويُقلب المؤشر بعد كل التزام', () async {
      final prefs = await seed({});
      final s = store();
      await s.load();
      await s.save({'page': 1});
      final firstA = prefs.get(slotA);
      await s.save({'page': 2});
      expect(prefs.get(pointer), 'b');
      expect(prefs.get(slotA), firstA, reason: 'الملتزم السابق لا يُلمس');
      final third = await s.save({'page': 3});
      expect(third.generation, 3);
      expect(prefs.get(pointer), 'a');
      expect((await store().load())!.data, {'page': 3});
    });

    test('[آلي] تعديل الخريطة بعد الاستدعاء أو بيانات السجل لا يتسرب',
        () async {
      await seed({});
      final s = store();
      await s.load();
      final data = {
        'page': 10,
        'nested': {'juz': 1},
      };
      final pending = s.save(data);
      data['page'] = 999;
      (data['nested']! as Map)['juz'] = 99;
      final saved = await pending;
      expect(saved.data, {
        'page': 10,
        'nested': {'juz': 1},
      });
      saved.data['page'] = 555;
      expect(s.current!.data['page'], 10);
    });

    test('[آلي] مفتاحا سجل لا يتداخلان', () async {
      await seed({});
      final one = store();
      final two = store(recordKey: 'other_record');
      await one.load();
      await two.load();
      await one.save({'page': 1});
      await two.save({'page': 2});
      expect((await store().load())!.data, {'page': 1});
      expect(
        (await store(recordKey: 'other_record').load())!.data,
        {'page': 2},
      );
    });
  });

  group('بوابة التحميل: لا كتابة قبل تحميل ناجح', () {
    test('[آلي] حفظ وحذف أثناء تحميل مؤخر مرفوضان، وبعده يعملان', () async {
      final prefs = await seed({
        slotA: _envelope(generation: 4, data: {'page': 40}),
        pointer: 'a',
      });
      final gate = Completer<SharedPreferences>();
      final s = store(prefsLoader: () => gate.future);
      await expectLater(s.save({'page': 1}), throwsStateError);
      await expectLater(s.clear(confirmed: true), throwsStateError);
      expect(prefs.get(pointer), 'a');

      gate.complete(prefs);
      expect((await s.load())!.data, {'page': 40});
      final saved = await s.save({'page': 41});
      expect(saved.generation, 5, reason: 'يُحسب من المحفوظ لا من الصفر');
    });

    test('[آلي] خطأ قراءة التخزين نفسه: فشل صريح وكتابات مرفوضة', () async {
      await seed({});
      final s = store(
        prefsLoader: () async => throw StateError('قراءة فاشلة مصطنعة'),
      );
      await expectLater(s.load(), throwsStateError);
      expect(s.loadSucceeded, isFalse);
      await expectLater(s.save({'page': 1}), throwsStateError);
    });
  });

  group('قتل منتصف كتابة محاكى', () {
    test('[آلي] خانة ناقصة مقطوعة والمؤشر على السابق: يسري السابق', () async {
      await seed({
        slotA: _envelope(generation: 1, data: {'page': 10}),
        slotB: '{"schemaVersion":1,"generation":2,"savedAtIso":"2026',
        pointer: 'a',
      });
      final record = await store().load();
      expect(record!.data, {'page': 10});
      expect(record.recovered, isFalse);
    });

    test('[آلي] خانة كاملة لم يُقلب إليها المؤشر غير ملتزمة ولو علت جيلاً',
        () async {
      final prefs = await seed({
        slotA: _envelope(generation: 1, data: {'page': 10}),
        slotB: _envelope(generation: 2, data: {'page': 20}),
        pointer: 'a',
      });
      final s = store();
      expect((await s.load())!.data, {'page': 10});
      // الحفظ التالي يكتب فوق غير الملتزمة نفسها بجيلها نفسه.
      final saved = await s.save({'page': 11});
      expect(saved.generation, 2);
      expect(prefs.get(pointer), 'b');
      expect((await store().load())!.data, {'page': 11});
    });
  });

  group('تلف واسترجاع', () {
    test('[آلي] نشطة معدّلة بعد checksumها: السابقة، والتحميل لا يكتب',
        () async {
      final tampered = _envelope(generation: 2, data: {'page': 20})
          .replaceFirst('"page":20', '"page":29');
      final prefs = await seed({
        slotA: _envelope(generation: 1, data: {'page': 10}),
        slotB: tampered,
        pointer: 'b',
      });
      final before = rawOf(prefs);
      final s = store();
      final record = await s.load();
      expect(record!.data, {'page': 10});
      expect(record.recovered, isTrue);
      expect(rawOf(prefs), before, reason: 'لا إصلاح مؤشر أثناء التحميل');

      // أول حفظ تالٍ يكتب فوق التالفة ويلتزم، فتُشفى الحالة بحفظ
      // حقيقي لا بترقيع تحميل.
      await s.save({'page': 12});
      expect(prefs.get(pointer), 'b');
      expect((await store().load())!.data, {'page': 12});
    });

    test('[آلي] نشطة JSON تالف أو نوع خاطئ أو مظروف ناقص: السابقة', () async {
      for (final broken in <Object>[
        '{تالف',
        42,
        jsonEncode({
          'schemaVersion': 1,
          'data': {'page': 20}
        }),
      ]) {
        await seed({
          slotA: _envelope(generation: 1, data: {'page': 10}),
          slotB: broken,
          pointer: 'b',
        });
        final record = await store().load();
        expect(record!.data, {'page': 10}, reason: 'تالف: $broken');
        expect(record.recovered, isTrue);
      }
    });

    test('[آلي] نطاق مستحيل سليم الـchecksum في النشطة: السابقة', () async {
      await seed({
        slotA: _envelope(generation: 1, data: {'page': 10}),
        slotB: _envelope(generation: 2, data: {'page': 9999}),
        pointer: 'b',
      });
      final record = await store(validate: pageInRange).load();
      expect(record!.data, {'page': 10});
      expect(record.recovered, isTrue);
    });

    test('[آلي] validate يرمي كإرجاعه false: الخانة غير قابلة للاستخدام',
        () async {
      await seed({
        slotA: _envelope(generation: 1, data: {'page': 10}),
        slotB: _envelope(generation: 2, data: {'page': 'نص'}),
        pointer: 'b',
      });
      final record = await store(
        validate: (data) => (data['page'] as int) <= 604,
      ).load();
      expect(record!.data, {'page': 10});
    });

    test('[آلي] مؤشر تالف نصاً أو نوعاً: أحدث خانة صالحة جيلاً', () async {
      for (final brokenPointer in <Object>['x', '', 7]) {
        await seed({
          slotA: _envelope(generation: 3, data: {'page': 30}),
          slotB: _envelope(generation: 2, data: {'page': 20}),
          pointer: brokenPointer,
        });
        final record = await store().load();
        expect(record!.data, {'page': 30}, reason: 'مؤشر: $brokenPointer');
        expect(record.recovered, isTrue);
      }
    });

    test('[آلي] مؤشر غائب وخانة صالحة حاضرة: تُسترد لا تُمحى', () async {
      await seed({
        slotB: _envelope(generation: 2, data: {'page': 20})
      });
      final record = await store().load();
      expect(record!.data, {'page': 20});
      expect(record.recovered, isTrue);
    });

    test('[آلي] مؤشر تالف وأحدث خانة تالفة: الصالحة الأقدم', () async {
      await seed({
        slotA: _envelope(generation: 1, data: {'page': 10}),
        slotB: '{تالف',
        pointer: 'x',
      });
      expect((await store().load())!.data, {'page': 10});
    });

    test('[آلي] كلتاهما تالفتان وحاضرتان: فشل صريح ولا كتابة ولا حذف',
        () async {
      final prefs = await seed({
        slotA: '{تالف',
        slotB: _envelope(generation: 2, data: {'page': 20})
            .replaceFirst('"page":20', '"page":29'),
        pointer: 'b',
      });
      final before = rawOf(prefs);
      final s = store();
      await expectLater(
        s.load(),
        throwsA(
          isA<ProtectedRecordLoadException>().having(
            (e) => e.kind,
            'kind',
            ProtectedRecordFailureKind.corruptData,
          ),
        ),
      );
      await expectLater(s.save({'page': 1}), throwsStateError);
      await expectLater(s.clear(confirmed: true), throwsStateError);
      expect(rawOf(prefs), before, reason: 'بتّات التالف كما هي');
    });

    test('[آلي] خانة تالفة وحيدة حاضرة: فشل صريح لا افتراضي', () async {
      final prefs = await seed({slotA: '{تالف', pointer: 'a'});
      final s = store();
      await expectLater(
        s.load(),
        throwsA(isA<ProtectedRecordLoadException>()),
      );
      await expectLater(s.save({'page': 1}), throwsStateError);
      expect(prefs.get(slotA), '{تالف');
    });
  });

  group('إصدارات المخطط', () {
    test('[آلي] أحدث من المدعوم في النشطة: رفض تحميل وكتابة بلا مساس',
        () async {
      final prefs = await seed({
        slotA: _envelope(generation: 1, data: {'page': 10}),
        slotB: _envelope(schemaVersion: 2, generation: 2, data: {'p': 20}),
        pointer: 'b',
      });
      final before = rawOf(prefs);
      final s = store();
      await expectLater(
        s.load(),
        throwsA(
          isA<ProtectedRecordLoadException>().having(
            (e) => e.kind,
            'kind',
            ProtectedRecordFailureKind.newerSchema,
          ),
        ),
      );
      await expectLater(s.save({'page': 1}), throwsStateError);
      await expectLater(s.clear(confirmed: true), throwsStateError);
      expect(rawOf(prefs), before);
    });

    test('[آلي] أحدث سليم في الاحتياط أيضاً يوقف، فلا تُدهس بيانات أحدث',
        () async {
      await seed({
        slotA: _envelope(generation: 1, data: {'page': 10}),
        slotB: _envelope(schemaVersion: 2, generation: 2, data: {'p': 20}),
        pointer: 'a',
      });
      final s = store();
      await expectLater(
        s.load(),
        throwsA(
          isA<ProtectedRecordLoadException>().having(
            (e) => e.kind,
            'kind',
            ProtectedRecordFailureKind.newerSchema,
          ),
        ),
      );
      await expectLater(s.save({'page': 1}), throwsStateError);
    });

    test('[آلي] أحدث تالف الـchecksum لا يُصدَّق إصداره: تسري الصالحة',
        () async {
      await seed({
        slotA: _envelope(generation: 1, data: {'page': 10}),
        slotB: _envelope(schemaVersion: 9, generation: 2, data: {'p': 20})
            .replaceFirst('"p":20', '"p":29'),
        pointer: 'a',
      });
      expect((await store().load())!.data, {'page': 10});
    });

    test('[آلي] أقدم عبر migrate: في الذاكرة أولاً، وعلى القرص بأول حفظ',
        () async {
      final prefs = await seed({
        slotA: _envelope(generation: 3, data: {'page': 40}),
        pointer: 'a',
      });
      final before = rawOf(prefs);
      ProtectedRecordStore v2() => store(
            schemaVersion: 2,
            migrate: (from, data) {
              expect(from, 1);
              return {'page': data['page'], 'juz': 2};
            },
          );
      final s = v2();
      final record = await s.load();
      expect(record!.data, {'page': 40, 'juz': 2});
      expect(record.schemaVersion, 2);
      expect(record.migratedFromVersion, 1);
      expect(record.generation, 3);
      expect(rawOf(prefs), before, reason: 'التحميل لا يثبّت الترحيل');

      final saved = await s.save({'page': 41, 'juz': 2});
      expect(saved.generation, 4);
      expect(saved.migratedFromVersion, isNull);
      final reopened = await v2().load();
      expect(reopened!.data, {'page': 41, 'juz': 2});
      expect(reopened.migratedFromVersion, isNull);
    });

    test('[آلي] أقدم بلا migrate وحده: فشل صريح لا افتراضي', () async {
      await seed({
        slotA: _envelope(generation: 1, data: {'page': 10}),
        pointer: 'a',
      });
      final s = store(schemaVersion: 2);
      await expectLater(
        s.load(),
        throwsA(isA<ProtectedRecordLoadException>()),
      );
      await expectLater(s.save({'page': 1}), throwsStateError);
    });

    test('[آلي] ترحيل يرمي: الخانة غير قابلة للاستخدام وتسري الأخرى', () async {
      await seed({
        slotA: _envelope(schemaVersion: 2, generation: 1, data: {'page': 10}),
        slotB: _envelope(generation: 2, data: {'page': 20}),
        pointer: 'b',
      });
      final record = await store(
        schemaVersion: 2,
        migrate: (from, data) => throw StateError('ترحيل مصطنع فاشل'),
      ).load();
      expect(record!.data, {'page': 10});
      expect(record.recovered, isTrue);
    });
  });

  group('كتابة مسلسلة ورفض وحذف', () {
    test('[آلي] عشر حفظات متزامنة: أجيال بترتيب الاستدعاء وآخرها الساري',
        () async {
      final prefs = await seed({});
      final s = store();
      await s.load();
      final results = await Future.wait([
        for (var i = 1; i <= 10; i++) s.save({'page': i}),
      ]);
      expect(
        [for (final r in results) r.generation],
        [for (var i = 1; i <= 10; i++) i],
      );
      expect(s.current!.data, {'page': 10});
      expect(prefs.get(pointer), 'b', reason: 'جيل زوجي من A ابتداءً');
      final reopened = await store().load();
      expect(reopened!.data, {'page': 10});
      expect(reopened.generation, 10);
    });

    test('[آلي] نطاق مستحيل عند الحفظ مرفوض والمحفوظ كما هو، والطابور حي',
        () async {
      final prefs = await seed({});
      final s = store(validate: pageInRange);
      await s.load();
      await s.save({'page': 10});
      final before = rawOf(prefs);
      await expectLater(s.save({'page': 9999}), throwsArgumentError);
      await expectLater(s.save({'page': -1}), throwsArgumentError);
      expect(rawOf(prefs), before);
      expect((await s.save({'page': 11})).generation, 2);
    });

    test('[آلي] بيانات ليست JSON مرفوضة قبل أي مساس', () async {
      final prefs = await seed({});
      final s = store();
      await s.load();
      await expectLater(
        s.save({'when': DateTime.utc(2026)}),
        throwsArgumentError,
      );
      expect(rawOf(prefs), {slotA: null, slotB: null, pointer: null});
    });

    test('[آلي] حذف بلا تأكيد مرفوض والبيانات سليمة', () async {
      final prefs = await seed({});
      final s = store();
      await s.load();
      await s.save({'page': 10});
      final before = rawOf(prefs);
      await expectLater(s.clear(confirmed: false), throwsArgumentError);
      expect(rawOf(prefs), before);
      expect(s.current!.data, {'page': 10});
    });

    test('[آلي] حذف مؤكَّد يزيل المفاتيح الثلاثة ويبدأ السجل من جديد',
        () async {
      final prefs = await seed({});
      final s = store();
      await s.load();
      await s.save({'page': 10});
      await s.save({'page': 20});
      await s.clear(confirmed: true);
      expect(rawOf(prefs), {slotA: null, slotB: null, pointer: null});
      expect(s.current, isNull);
      expect(await store().load(), isNull);
      final saved = await s.save({'page': 1});
      expect(saved.generation, 1);
      expect((await store().load())!.data, {'page': 1});
    });

    test('[آلي] حذف مؤكَّد في الطابور لا يسبق حفظاً قبله', () async {
      final prefs = await seed({});
      final s = store();
      await s.load();
      final saving = s.save({'page': 10});
      final clearing = s.clear(confirmed: true);
      await saving;
      await clearing;
      expect(rawOf(prefs), {slotA: null, slotB: null, pointer: null});
      expect(s.current, isNull);
    });
  });
}

/// مظروف مزروع بمواصفة الصيغة نفسها، مكررة هنا قصداً (انظر رأس الملف).
String _envelope({
  int schemaVersion = 1,
  required int generation,
  String savedAtIso = '2026-12-20T10:00:00.000Z',
  required Map<String, dynamic> data,
}) {
  final payload = jsonEncode({
    'schemaVersion': schemaVersion,
    'generation': generation,
    'savedAtIso': savedAtIso,
    'data': data,
  });
  return jsonEncode({
    'schemaVersion': schemaVersion,
    'generation': generation,
    'savedAtIso': savedAtIso,
    'checksum': _crc32(utf8.encode(payload)).toRadixString(16).padLeft(8, '0'),
    'data': data,
  });
}

int _crc32(List<int> bytes) {
  var crc = 0xFFFFFFFF;
  for (final byte in bytes) {
    crc ^= byte;
    for (var bit = 0; bit < 8; bit++) {
      crc = crc & 1 != 0 ? (crc >> 1) ^ 0xEDB88320 : crc >> 1;
    }
  }
  return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}
