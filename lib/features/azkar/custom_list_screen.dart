import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/colors.dart';
import 'azkar_data.dart';
import 'azkar_providers.dart';

/// إنشاء/تعديل القائمة المخصصة: اختيار أذكار من كل الأقسام بالبحث
/// والتحديد، مع اسم للقائمة. تُحفظ محلياً في shared_preferences.
class CustomListScreen extends ConsumerStatefulWidget {
  const CustomListScreen({super.key});

  @override
  ConsumerState<CustomListScreen> createState() => _CustomListScreenState();
}

class _CustomListScreenState extends ConsumerState<CustomListScreen> {
  late final TextEditingController _nameController;
  late Set<String> _selected;
  String _query = '';

  @override
  void initState() {
    super.initState();
    final current = ref.read(azkarCustomListProvider);
    _nameController = TextEditingController(text: current.name);
    _selected = {...current.ids};
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  String _normalize(String value) => value
      .replaceAll(RegExp(r'[\u064B-\u0652\u0670]'), '')
      .replaceAll('إ', 'ا')
      .replaceAll('أ', 'ا')
      .replaceAll('آ', 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي')
      .trim();

  Future<void> _save() async {
    // نحفظ بترتيب الأقسام الأصلي حتى تبقى القائمة مرتبة.
    final orderedIds = <String>[
      for (final category in azkarCategories)
        for (final item in category.items)
          if (_selected.contains(item.id)) item.id,
    ];
    final previousIds = ref.read(azkarCustomListProvider).ids;
    await ref.read(azkarCustomListProvider.notifier).save(
          name: _nameController.text,
          ids: orderedIds,
        );
    // التقدم المحفوظ موضع داخل القائمة؛ إن تغيّرت الأذكار صار الموضع
    // يشير لذكر آخر، فنمسحه لتبدأ القائمة الجديدة من أولها.
    if (previousIds.join(',') != orderedIds.join(',')) {
      await ref.read(azkarProgressProvider.notifier).clear('custom');
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('حُفظت قائمتك (${orderedIds.length} ذكر)')),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = _normalize(_query);

    return Scaffold(
      appBar: AppBar(title: const Text('قائمتي المخصصة')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Column(
                children: [
                  TextField(
                    controller: _nameController,
                    decoration: const InputDecoration(
                      labelText: 'اسم القائمة',
                      hintText: 'مثال: أذكاري قبل النوم',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SearchBar(
                    hintText: 'ابحث في الأذكار',
                    leading: const Icon(Icons.search),
                    onChanged: (value) => setState(() => _query = value),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'اخترت ${_selected.length} ذكر',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: RafiqColors.gold,
                        ),
                      ),
                      if (_selected.isNotEmpty)
                        TextButton(
                          onPressed: () => setState(_selected.clear),
                          child: const Text('مسح الاختيار'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  for (final category in azkarCategories) ...[
                    Builder(
                      builder: (context) {
                        final visible = category.items
                            .where(
                              (item) =>
                                  query.isEmpty ||
                                  _normalize(item.text).contains(query) ||
                                  _normalize(category.title).contains(query),
                            )
                            .toList();
                        if (visible.isEmpty) return const SizedBox.shrink();
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 16, bottom: 4),
                              child: Text(
                                category.title,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                            ),
                            for (final item in visible)
                              CheckboxListTile(
                                value: _selected.contains(item.id),
                                activeColor: RafiqColors.emerald,
                                title: Text(
                                  item.text,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(height: 1.5),
                                ),
                                subtitle: Text(
                                  'يُكرر ${item.repeat} — ${item.source}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                onChanged: (checked) {
                                  setState(() {
                                    if (checked ?? false) {
                                      _selected.add(item.id);
                                    } else {
                                      _selected.remove(item.id);
                                    }
                                  });
                                },
                              ),
                          ],
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: FilledButton.icon(
                onPressed: _selected.isEmpty ? null : _save,
                icon: const Icon(Icons.save_outlined),
                label: Text('حفظ القائمة (${_selected.length})'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  backgroundColor: RafiqColors.emerald,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
