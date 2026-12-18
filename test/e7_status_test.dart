import 'package:flutter_test/flutter_test.dart';
import 'package:rafiq/features/prayer/prayer_logic.dart';

/// اختبارات E7: بطاقة جدولة صادقة وطلب إذن مرة واحدة فقط.
/// قرارات نقية بالكامل — لا نظام ولا جدولة في الاختبارات.
void main() {
  SyncDisplayStatus status({
    bool stopped = false,
    bool demo = false,
    bool permitted = true,
    bool incomplete = false,
    bool exact = true,
  }) => syncDisplayStatus(
    stoppedByUser: stopped,
    skippedDemoData: demo,
    notificationsPermitted: permitted,
    incomplete: incomplete,
    exactScheduling: exact,
  );

  group('E7 مصفوفة حالة البطاقة', () {
    test('سليمة دقيقة وتقريبية', () {
      expect(status(), SyncDisplayStatus.okExact);
      expect(status(exact: false), SyncDisplayStatus.okInexact);
    });

    test('إذن ممنوع لا يقول مجدول أبداً، دقيقاً أو تقريبياً أو ناقصاً', () {
      for (final exact in [true, false]) {
        for (final incomplete in [true, false]) {
          expect(
            status(permitted: false, exact: exact, incomplete: incomplete),
            SyncDisplayStatus.permissionDenied,
          );
        }
      }
    });

    test('ناقصة لا تتنكر نجاحاً', () {
      expect(status(incomplete: true), SyncDisplayStatus.incomplete);
      expect(
        status(incomplete: true, exact: false),
        SyncDisplayStatus.incomplete,
      );
    });

    test('متوقفة باختيار المستخدم ليست فشل إذن، وتسبق كل شيء', () {
      expect(
        status(stopped: true, permitted: false, exact: false),
        SyncDisplayStatus.stoppedByUser,
      );
      expect(
        status(stopped: true, demo: true),
        SyncDisplayStatus.stoppedByUser,
      );
    });

    test('تجريبي E5 كما هو قبل إذن ونقص', () {
      expect(
        status(demo: true, permitted: false, incomplete: true),
        SyncDisplayStatus.demoData,
      );
    });

    test('كل المدخلات الـ32 تخرج حالة، ولا مجدول مع إذن ممنوع', () {
      var count = 0;
      for (final stopped in [true, false]) {
        for (final demo in [true, false]) {
          for (final permitted in [true, false]) {
            for (final incomplete in [true, false]) {
              for (final exact in [true, false]) {
                count++;
                final s = status(
                  stopped: stopped,
                  demo: demo,
                  permitted: permitted,
                  incomplete: incomplete,
                  exact: exact,
                );
                if (!permitted) {
                  expect(
                    s,
                    isNot(
                      anyOf(
                        SyncDisplayStatus.okExact,
                        SyncDisplayStatus.okInexact,
                        SyncDisplayStatus.incomplete,
                      ),
                    ),
                  );
                }
              }
            }
          }
        }
      }
      expect(count, 32);
    });
  });

  group('E7 طلب الإذن مرة واحدة', () {
    bool should({
      bool requested = false,
      bool permitted = false,
      bool enabled = true,
    }) => shouldRequestNotificationPermissionOnce(
      requestedBefore: requested,
      notificationsPermitted: permitted,
      notificationsEnabled: enabled,
    );

    test('أول تشغيل بلا إذن وإشعارات مفعلة: اطلب', () {
      expect(should(), isTrue);
    });

    test('لا طلب ثانٍ بعد رفض أو ليس الآن', () {
      expect(should(requested: true), isFalse);
    });

    test('لا طلب والإذن ممنوح (مستخدم حالي لا يرى شيئاً)', () {
      expect(should(permitted: true), isFalse);
    });

    test('لا طلب وإشعارات رفيق متوقفة باختيار المستخدم', () {
      expect(should(enabled: false), isFalse);
    });
  });
}
