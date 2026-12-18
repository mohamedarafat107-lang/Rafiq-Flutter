import 'dart:async';

import 'package:home_widget/home_widget.dart';

/// حارس جيل كتابة الويدجت (مرحلة 1، مراجعة ما قبل CI).
///
/// المشكلة: محرك E2 يحمي الإشعارات لا الويدجت. جسما مزامنة متزامنان
/// يستلمان نتيجة حلقة E2 نفسها ثم كلاهما يكتب الويدجت مفتاحاً مفتاحاً،
/// فكان ممكناً فوز قديم أو خليط مفاتيح من مزامنتين.
///
/// العقد: الجيل يُخصَّص عند بدء المزامنة قبل أي انتظار، فالأحدث بدءاً
/// أكبر جيلاً دائماً. الكتابات مسلسلة (لا تداخل مفاتيح أبداً)، وكتابة
/// جيلها أصغر من أعلى جيل وصل تُسقط، وكتابة منتظرة وصل أحدث منها
/// تُتخطى قبل أن تبدأ. مزامنة لا تكتب (تجريبي E5) لا ترفع السقف،
/// فلا تحجب كتابة صالحة أقدم منها.
class WidgetUpdateSequencer {
  int _counter = 0;
  int _highestEnqueued = 0;
  Future<void> _chain = Future<void>.value();

  int nextGeneration() => ++_counter;

  /// يرجع true إن كُتبت فعلاً، false إن أُسقطت كقديمة.
  Future<bool> run(int generation, Future<void> Function() write) {
    if (generation < _highestEnqueued) return Future<bool>.value(false);
    if (generation > _highestEnqueued) _highestEnqueued = generation;
    final result = Completer<bool>();
    _chain = _chain.then((_) async {
      if (generation < _highestEnqueued) {
        result.complete(false);
        return;
      }
      try {
        await write();
        result.complete(true);
      } catch (error, stack) {
        result.completeError(error, stack);
      }
    });
    return result.future;
  }
}

/// خدمة ويدجت الشاشة الرئيسية (المرحلة السادسة) فوق home_widget:
/// Dart يحفظ نصوصاً جاهزة، وكود أندرويد الأصلي (RemoteViews) يعرضها
/// ويتقدّم للصلاة التالية وحده عند كل تحديث. الويدجت نفسه لا يُبنى
/// بـFlutter — هذا حدّ الحزمة والنظام معاً.
class PrayerWidgetService {
  PrayerWidgetService._();

  static final PrayerWidgetService instance = PrayerWidgetService._();

  final WidgetUpdateSequencer _sequencer = WidgetUpdateSequencer();

  /// جيل مزامنة جديد: يُطلب عند بدء المزامنة قبل أي انتظار.
  int nextGeneration() => _sequencer.nextGeneration();

  /// اسم كلاس مستقبل الويدجت في أندرويد (نفس الاسم في المانيفست).
  static const String androidProviderName = 'RafiqPrayerWidgetProvider';
  static const String qualifiedAndroidName =
      'com.arafat.rafiq.RafiqPrayerWidgetProvider';

  /// حفظ بيانات الويدجت وطلب تحديثه فوراً، مسلسلاً وبحارس جيل.
  /// `widget_days_v2` يُكتب أخيراً كمفتاح الالتزام: العرض الجديد يقرأه
  /// وحده (مدينة ووسم تحديث بداخله)، فقتل منتصف الكتابة يبقي v2
  /// السابق كاملاً لا خليطاً معروضاً؛ المفاتيح القديمة للرجوع لنسخة
  /// أقدم فقط وقد تختلط عند قتل منتصف كتابة — حدّ موثق لا يمس العرض.
  Future<void> update(Map<String, String> data, {int? generation}) async {
    final gen = generation ?? nextGeneration();
    try {
      await _sequencer.run(gen, () async {
        final entries = data.entries.toList()
          ..sort((a, b) => (a.key == 'widget_days_v2' ? 1 : 0)
              .compareTo(b.key == 'widget_days_v2' ? 1 : 0));
        for (final entry in entries) {
          await HomeWidget.saveWidgetData<String>(entry.key, entry.value);
        }
        await HomeWidget.updateWidget(
          name: androidProviderName,
          androidName: androidProviderName,
          qualifiedAndroidName: qualifiedAndroidName,
        );
      });
    } catch (_) {
      // الويدجت تحسين إضافي: فشله لا يكسر المواقيت أو الإشعارات.
    }
  }

  /// طلب إضافة الويدجت للشاشة الرئيسية (أندرويد 8+ إن دعمها المشغّل).
  /// يرجع false عند عدم الدعم، وعندها تُعرض تعليمات الإضافة اليدوية.
  Future<bool> requestPin() async {
    try {
      await HomeWidget.requestPinWidget(
        name: androidProviderName,
        androidName: androidProviderName,
        qualifiedAndroidName: qualifiedAndroidName,
      );
      return true;
    } catch (_) {
      return false;
    }
  }
}
