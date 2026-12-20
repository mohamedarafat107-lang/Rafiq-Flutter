import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/storage/user_backup.dart';

/// نسخة يدوية دنيا من بيانات المستخدم (مرحلة حماية البيانات،
/// خطة 2.1 مرحلة د): نص واحد يُنسخ فيحفظه المستخدم عند نفسه
/// (ملاحظة، ملف، رسالة لنفسه)، ويُلصق للاسترجاع.
///
/// حدود صريحة تظهر للمستخدم لا تُخفى: لا ملف تلقائي ولا سحابة
/// ولا نسخ شامل بعد (ذاك مرحلة ما بعد رمضان)، والنسخة تحمل موقعه
/// وإعداداته فهي خاصة به. كاش القرآن والمواقيت لا يُنقل عمداً:
/// يُجلب من جديد، والأذان والويدجت يعيدان المزامنة عند الفتح
/// التالي من الإعدادات المستورَدة — لذلك يُغلق التطبيق بعد
/// استيراد ناجح، فحالة الذاكرة القديمة لا تكتب فوق المستورَد.
class BackupCard extends StatefulWidget {
  const BackupCard({super.key});

  @override
  State<BackupCard> createState() => _BackupCardState();
}

class _BackupCardState extends State<BackupCard> {
  bool _journalPending = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _checkJournal();
  }

  Future<void> _checkJournal() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() => _journalPending = prefs.containsKey(userBackupJournalKey));
  }

  void _say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _copyBackup() async {
    setState(() => _busy = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      final result = exportUserBackup(prefs);
      if (result.keyCount == 0) {
        _say('لا توجد بيانات محفوظة بعد لنسخها.');
        return;
      }
      await Clipboard.setData(ClipboardData(text: result.text));
      final skipped = result.skipped.isEmpty
          ? ''
          : ' تُرك ${result.skipped.length} قسم لم نستطع قراءته، ولم نلمسه.';
      _say(
        'نُسخت نسختك (${result.keyCount} قسماً). الصقها الآن في مكان '
        'آمن عندك — ملاحظة أو ملف — فهي تحمل موقعك وإعداداتك.$skipped',
      );
    } catch (_) {
      _say('تعذر تجهيز النسخة. لم نلمس بياناتك.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    final controller = TextEditingController();
    final pasted = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('استرجاع نسخة رفيق'),
        content: TextField(
          controller: controller,
          maxLines: 5,
          minLines: 3,
          decoration: const InputDecoration(
            hintText: 'الصق نص النسخة هنا',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: const Text('فحص النسخة'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (pasted == null || pasted.trim().isEmpty || !mounted) return;

    // فحص كامل بلا أي كتابة قبل سؤال التأكيد.
    final inspection = inspectUserBackup(pasted);
    if (!inspection.ok) {
      _say(inspection.error ?? 'هذه ليست نسخة رفيق صالحة. لم نلمس بياناتك.');
      return;
    }
    final when = inspection.createdAt?.toLocal();
    final whenText = when == null
        ? 'غير معروف التاريخ'
        : '${when.year}/${when.month}/${when.day} '
            '${when.hour.toString().padLeft(2, '0')}:'
            '${when.minute.toString().padLeft(2, '0')}';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تأكيد الاسترجاع'),
        content: Text(
          'نسخة بتاريخ $whenText، فيها ${inspection.keyCount} قسماً '
          '(الموقع والإعدادات والتقدم والمفضلة والسبحة).\n\n'
          'ستحل هذه الأقسام محل الحالية، وما ليس في النسخة يبقى كما '
          'هو. إن انقطع الاسترجاع في المنتصف ترجع بياناتك الحالية '
          'كاملة عند الفتح التالي.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('ليس الآن'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('استرجع'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      final result = await importUserBackup(prefs, pasted);
      if (!mounted) return;
      if (!result.ok) {
        _say(result.error ?? 'تعذر الاسترجاع. بياناتك كما هي.');
        return;
      }
      // حالة الذاكرة ما زالت ما قبل الاسترجاع؛ الإغلاق يمنع أي
      // كتابة قديمة فوق المستورَد، والفتح التالي يعيد مزامنة
      // الأذان والويدجت من الإعدادات المستورَدة.
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: const Text('تم الاسترجاع'),
          content: const Text(
            'رجعت بياناتك. سنغلق رفيق الآن، وافتحه من جديد حتى '
            'يقرأها كلها ويعيد ضبط الأذان والويدجت عليها.',
          ),
          actions: [
            FilledButton(
              onPressed: () => SystemNavigator.pop(),
              child: const Text('إغلاق رفيق الآن'),
            ),
          ],
        ),
      );
    } catch (_) {
      _say('تعذر الاسترجاع. بياناتك كما هي.');
    } finally {
      if (mounted) setState(() => _busy = false);
      await _checkJournal();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.shield_outlined),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'نسخة من بياناتك',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'انسخ موقعك وإعداداتك وتقدمك ومفضلتك وسبحتك في نص واحد '
              'تحفظه عندك، واسترجعه لو تغيّر هاتفك. لا سحابة ولا رفع '
              'لأي مكان: النص في يدك أنت، وفيه موقعك فاحفظه في مكان آمن.',
            ),
            if (_journalPending) ...[
              const SizedBox(height: 8),
              Text(
                'يوجد استرجاع لم يكتمل محفوظ على الجهاز. أغلق رفيق '
                'وافتحه من جديد حتى ترجع بياناتك كما كانت قبله.',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: _busy ? null : _copyBackup,
                  icon: const Icon(Icons.copy_outlined),
                  label: const Text('نسخ نسختي'),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _restore,
                  icon: const Icon(Icons.restore_outlined),
                  label: const Text('استرجاع نسخة'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
