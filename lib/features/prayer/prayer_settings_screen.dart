import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/colors.dart';
import '../../core/notifications/notification_service.dart';
import '../../core/notifications/widget_service.dart';
import 'prayer_logic.dart';
import 'prayer_models.dart';
import 'prayer_providers.dart';
import 'prayer_screen.dart' show prayerIcon;

/// إعدادات المواقيت والأذان والويدجت (المرحلة السادسة).
/// كل تغيير يُحفظ فوراً ويعيد جدولة الإشعارات وتحديث الويدجت تلقائياً
/// عبر prayerSyncProvider.
class PrayerSettingsScreen extends ConsumerStatefulWidget {
  const PrayerSettingsScreen({super.key});

  static const String routeName = '/prayer-settings';

  @override
  ConsumerState<PrayerSettingsScreen> createState() =>
      _PrayerSettingsScreenState();
}

class _PrayerSettingsScreenState extends ConsumerState<PrayerSettingsScreen>
    with WidgetsBindingObserver {
  bool? _notificationsEnabledInSystem;
  bool? _exactSchedulingAllowed;
  bool _locating = false;

  static const _preAlertChoices = [0, 5, 10, 15, 20, 30, 45, 60];
  static const _iqamaChoices = [5, 10, 15, 20, 25, 30, 45];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshPermissionStates();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// E8: بلاطات الأذونات لا تتجمد بعد منح أو سحب من إعدادات النظام.
  /// الجدولة نفسها مسؤولية مراقب الهيكل الواحد، لا هذه الشاشة.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshPermissionStates();
  }

  Future<void> _refreshPermissionStates() async {
    final service = NotificationService.instance;
    final notifications = await service.areNotificationsEnabled();
    final exact = await service.canScheduleExact();
    if (!mounted) return;
    setState(() {
      _notificationsEnabledInSystem = notifications;
      _exactSchedulingAllowed = exact;
    });
  }

  void _snack(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _update(PrayerSettings settings) =>
      ref.read(prayerSettingsProvider.notifier).saveSettings(settings);

  Future<T?> _pickFromList<T>({
    required String title,
    required List<({T value, String label, bool selected})> options,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Text(
                title,
                style: Theme.of(sheetContext).textTheme.titleMedium,
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final option in options)
                    ListTile(
                      title: Text(option.label),
                      trailing: option.selected
                          ? const Icon(
                              Icons.check_circle,
                              color: RafiqColors.emerald,
                            )
                          : null,
                      onTap: () => Navigator.of(sheetContext).pop(option.value),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(prayerSettingsProvider);
    final syncAsync = ref.watch(prayerSyncProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('إعدادات المواقيت والأذان')),
      body: settingsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(child: Text('تعذر تحميل الإعدادات')),
        data: (settings) => LayoutBuilder(
          builder: (context, constraints) {
            final maxWidth = constraints.maxWidth > 640
                ? 640.0
                : double.infinity;
            return Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                  children: [
                    _SyncStatusCard(syncAsync: syncAsync),
                    const SizedBox(height: 16),
                    _sectionTitle(theme, 'الموقع'),
                    _locationCard(settings),
                    const SizedBox(height: 16),
                    _sectionTitle(theme, 'طريقة الحساب والمذهب'),
                    _methodCard(settings),
                    const SizedBox(height: 16),
                    _sectionTitle(theme, 'فروق يدوية بالدقائق'),
                    _tuneCard(settings),
                    const SizedBox(height: 16),
                    _sectionTitle(theme, 'الأذان والإشعارات'),
                    _permissionsCard(settings),
                    const SizedBox(height: 10),
                    _fajrCard(settings),
                    const SizedBox(height: 10),
                    _perPrayerCard(settings),
                    const SizedBox(height: 10),
                    _soundLimitsCard(settings),
                    const SizedBox(height: 10),
                    _testCard(),
                    const SizedBox(height: 16),
                    _sectionTitle(theme, 'ويدجت الشاشة الرئيسية'),
                    _widgetCard(),
                    const SizedBox(height: 16),
                    _sectionTitle(theme, 'حتى لا يتأخر الأذان'),
                    _batteryCard(),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _sectionTitle(ThemeData theme, String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(title, style: theme.textTheme.titleMedium),
    );
  }

  // ------------------------------------------------------------ الموقع
  Widget _locationCard(PrayerSettings settings) {
    final location = settings.effectiveLocation;
    return Card(
      child: Column(
        children: [
          RadioGroup<LocationMode>(
            groupValue: settings.locationMode,
            onChanged: (mode) async {
              if (mode == null) return;
              if (mode == LocationMode.gps && !settings.hasGpsLocation) {
                await _locateWithGps();
              } else {
                await _update(settings.copyWith(locationMode: mode));
              }
            },
            child: const Column(
              children: [
                RadioListTile<LocationMode>(
                  value: LocationMode.gps,
                  title: Text('موقعي تلقائياً (GPS)'),
                  subtitle: Text('الأدق، ويتحدث عند تحركك مسافة مؤثرة'),
                ),
                RadioListTile<LocationMode>(
                  value: LocationMode.manual,
                  title: Text('اختيار محافظة يدوياً'),
                  subtitle: Text('27 محافظة مصرية بإحداثيات عواصمها'),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.my_location_outlined),
            title: Text(
              settings.hasGpsLocation
                  ? 'إحداثيات GPS المحفوظة: '
                        '${settings.gpsLatitude!.toStringAsFixed(4)}، '
                        '${settings.gpsLongitude!.toStringAsFixed(4)}'
                  : 'لم يُحدد موقع GPS بعد',
            ),
            subtitle: Text('المواقيت الحالية محسوبة على: ${location.label}'),
            trailing: _locating
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : TextButton(
                    onPressed: _locateWithGps,
                    child: const Text('تحديد موقعي'),
                  ),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.location_city_outlined),
            title: const Text('المحافظة'),
            subtitle: Text(governorateById(settings.governorateId).label),
            trailing: const Icon(Icons.chevron_left),
            onTap: () async {
              final picked = await _pickFromList<String>(
                title: 'اختر المحافظة',
                options: [
                  for (final governorate in egyptianGovernorates)
                    (
                      value: governorate.id,
                      label: governorate.label,
                      selected: governorate.id == settings.governorateId,
                    ),
                ],
              );
              if (picked != null) {
                await _update(
                  settings.copyWith(
                    governorateId: picked,
                    locationMode: LocationMode.manual,
                  ),
                );
              }
            },
          ),
        ],
      ),
    );
  }

  Future<void> _locateWithGps() async {
    setState(() => _locating = true);
    final error = await ref
        .read(prayerSettingsProvider.notifier)
        .useGpsLocation();
    if (!mounted) return;
    setState(() => _locating = false);
    _snack(error ?? 'تم تحديد موقعك، والمواقيت والأذان على إحداثياتك الآن');
  }

  // ------------------------------------------------- الطريقة والمذهب
  Widget _methodCard(PrayerSettings settings) {
    return Card(
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.calculate_outlined),
            title: const Text('طريقة الحساب'),
            subtitle: Text(calculationMethodLabel(settings.methodId)),
            trailing: const Icon(Icons.chevron_left),
            onTap: () async {
              final picked = await _pickFromList<int>(
                title: 'طريقة حساب المواقيت',
                options: [
                  for (final method in calculationMethods)
                    (
                      value: method.id,
                      label: method.label,
                      selected: method.id == settings.methodId,
                    ),
                ],
              );
              if (picked != null) {
                await _update(settings.copyWith(methodId: picked));
              }
            },
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('مذهب صلاة العصر'),
                const SizedBox(height: 4),
                Text(
                  'الشافعي (الجمهور) هو المعمول به في مصر، والحنفي يؤخر العصر.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 10),
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 0, label: Text('شافعي')),
                    ButtonSegment(value: 1, label: Text('حنفي')),
                  ],
                  selected: {settings.school},
                  onSelectionChanged: (selection) =>
                      _update(settings.copyWith(school: selection.first)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------ الفروق
  Widget _tuneCard(PrayerSettings settings) {
    return Card(
      child: Column(
        children: [
          const ListTile(
            leading: Icon(Icons.more_time_outlined),
            title: Text('تقديم أو تأخير كل صلاة بالدقائق'),
            subtitle: Text(
              'لمطابقة مسجدك أو تقويمك المحلي إن اختلف بدقائق. '
              'تُطبق على المواقيت والأذان والويدجت معاً.',
            ),
          ),
          const Divider(height: 1),
          for (final key in PrayerKey.values)
            ListTile(
              dense: true,
              leading: Icon(prayerIcon(key)),
              title: Text(key.arabicName),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.remove_circle_outline),
                    tooltip: 'تقديم دقيقة',
                    onPressed: settings.tuneFor(key) <= -30
                        ? null
                        : () => _update(
                            settings.withTune(key, settings.tuneFor(key) - 1),
                          ),
                  ),
                  SizedBox(
                    width: 52,
                    child: Text(
                      settings.tuneFor(key) == 0
                          ? 'بدون فرق'
                          : '${settings.tuneFor(key) > 0 ? '+' : ''}${settings.tuneFor(key)} د',
                      textAlign: TextAlign.center,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.add_circle_outline),
                    tooltip: 'تأخير دقيقة',
                    onPressed: settings.tuneFor(key) >= 30
                        ? null
                        : () => _update(
                            settings.withTune(key, settings.tuneFor(key) + 1),
                          ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------- الصلاحيات
  Widget _permissionsCard(PrayerSettings settings) {
    final theme = Theme.of(context);
    return Card(
      child: Column(
        children: [
          SwitchListTile(
            secondary: const Icon(Icons.notifications_active_outlined),
            title: const Text('إشعارات الصلاة'),
            subtitle: const Text(
              'مفتاح عام: إيقافه يوقف الأذان والتنبيهات والإقامة معاً',
            ),
            value: settings.notificationsEnabled,
            activeThumbColor: RafiqColors.emerald,
            onChanged: (value) async {
              await _update(settings.copyWith(notificationsEnabled: value));
              if (value) await _refreshPermissionStates();
            },
          ),
          const Divider(height: 1),
          ListTile(
            leading: Icon(
              _notificationsEnabledInSystem == true
                  ? Icons.check_circle_outline
                  : Icons.error_outline,
              color: _notificationsEnabledInSystem == true
                  ? RafiqColors.emerald
                  : theme.colorScheme.error,
            ),
            title: const Text('إذن الإشعارات في الهاتف'),
            subtitle: Text(
              _notificationsEnabledInSystem == null
                  ? 'جارٍ التحقق…'
                  : _notificationsEnabledInSystem!
                  ? 'ممنوح — الإشعارات تظهر'
                  : 'غير ممنوح — لن يظهر أذان ولا تنبيه حتى تمنحه',
            ),
            trailing: _notificationsEnabledInSystem == true
                ? null
                : TextButton(
                    onPressed: () async {
                      final granted = await NotificationService.instance
                          .requestNotificationsPermission();
                      await _refreshPermissionStates();
                      _snack(
                        granted
                            ? 'تم منح إذن الإشعارات'
                            : 'لم يُمنح الإذن. فعّله من إعدادات التطبيق في الهاتف ← الإشعارات',
                      );
                    },
                    child: const Text('منح الإذن'),
                  ),
          ),
          const Divider(height: 1),
          ListTile(
            leading: Icon(
              _exactSchedulingAllowed == true
                  ? Icons.alarm_on_outlined
                  : Icons.alarm_off_outlined,
              color: _exactSchedulingAllowed == true
                  ? RafiqColors.emerald
                  : theme.colorScheme.error,
            ),
            title: const Text('الجدولة الدقيقة على وقت الصلاة'),
            subtitle: Text(
              _exactSchedulingAllowed == null
                  ? 'جارٍ التحقق…'
                  : _exactSchedulingAllowed!
                  ? 'مسموحة — الأذان على الوقت تماماً'
                  : 'غير مسموحة — قد يتأخر الإشعار دقائق. '
                        'امنح «المنبهات والتذكيرات» لرفيق من صفحة النظام',
            ),
            trailing: _exactSchedulingAllowed == true
                ? null
                : TextButton(
                    onPressed: () async {
                      await NotificationService.instance
                          .requestExactAlarmsPermission();
                      await _refreshPermissionStates();
                    },
                    child: const Text('فتح الإعداد'),
                  ),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------- الفجر
  Widget _fajrCard(PrayerSettings settings) {
    final fajr = settings.notificationFor(PrayerKey.fajr);
    return Card(
      color: RafiqColors.emerald.withValues(alpha: 0.07),
      child: Column(
        children: [
          const ListTile(
            leading: Icon(Icons.nightlight_outlined),
            title: Text('إعدادات الفجر الخاصة'),
            subtitle: Text(
              'للفجر تفعيله وصوته وتنبيهه المبكر المستقل عن باقي الصلوات، '
              'حتى لا يوقظك أذان كامل إن لم ترد، أو ينبهك قبله بوقت أطول.',
            ),
          ),
          _prayerNotificationEditor(settings, PrayerKey.fajr, fajr),
        ],
      ),
    );
  }

  Widget _perPrayerCard(PrayerSettings settings) {
    return Card(
      child: Column(
        children: [
          const ListTile(
            leading: Icon(Icons.mosque_outlined),
            title: Text('كل صلاة على حدة'),
            subtitle: Text('تفعيل، صوت، تنبيه قبل الصلاة، وإشعار إقامة'),
          ),
          for (final key in PrayerKey.values.where(
            (key) => key != PrayerKey.fajr,
          )) ...[
            const Divider(height: 1),
            ExpansionTile(
              leading: Icon(prayerIcon(key)),
              title: Text(key.arabicName),
              subtitle: Text(_summaryOf(settings.notificationFor(key))),
              children: [
                _prayerNotificationEditor(
                  settings,
                  key,
                  settings.notificationFor(key),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  String _summaryOf(PrayerNotificationSetting setting) {
    if (!setting.enabled) return 'معطّل';
    final parts = <String>[setting.sound.label];
    if (setting.preAlertMinutes > 0) {
      parts.add('تنبيه قبلها بـ${setting.preAlertMinutes} دقيقة');
    }
    if (setting.iqamaEnabled) {
      parts.add('إقامة بعد ${setting.iqamaMinutes} دقيقة');
    }
    return parts.join(' • ');
  }

  Widget _prayerNotificationEditor(
    PrayerSettings settings,
    PrayerKey key,
    PrayerNotificationSetting setting,
  ) {
    Future<void> save(PrayerNotificationSetting updated) =>
        _update(settings.withNotification(key, updated));

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              key == PrayerKey.sunrise
                  ? 'تنبيه الشروق'
                  : 'إشعار ${key.arabicName}',
            ),
            value: setting.enabled,
            activeThumbColor: RafiqColors.emerald,
            onChanged: (value) => save(setting.copyWith(enabled: value)),
          ),
          if (setting.enabled) ...[
            const Text('الصوت'),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                for (final sound in AdhanSound.values)
                  ChoiceChip(
                    label: Text(
                      key == PrayerKey.sunrise && sound == AdhanSound.fullAdhan
                          ? 'أذان كامل (غير متاح للشروق)'
                          : sound.label,
                    ),
                    selected: setting.sound == sound,
                    onSelected:
                        key == PrayerKey.sunrise &&
                            sound == AdhanSound.fullAdhan
                        ? null
                        : (_) => save(setting.copyWith(sound: sound)),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Expanded(child: Text('تنبيه قبل الصلاة')),
                TextButton(
                  onPressed: () async {
                    final picked = await _pickFromList<int>(
                      title: 'تنبيه قبل ${key.arabicName}',
                      options: [
                        for (final minutes in _preAlertChoices)
                          (
                            value: minutes,
                            label: minutes == 0
                                ? 'بدون تنبيه مبكر'
                                : 'قبلها بـ$minutes دقيقة',
                            selected: minutes == setting.preAlertMinutes,
                          ),
                      ],
                    );
                    if (picked != null) {
                      await save(setting.copyWith(preAlertMinutes: picked));
                    }
                  },
                  child: Text(
                    setting.preAlertMinutes == 0
                        ? 'بدون'
                        : 'قبلها بـ${setting.preAlertMinutes} دقيقة',
                  ),
                ),
              ],
            ),
            if (key.isObligatory)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('إشعار إقامة'),
                subtitle: Text(
                  setting.iqamaEnabled
                      ? 'بعد الأذان بـ${setting.iqamaMinutes} دقيقة'
                      : 'تذكير بوقت الإقامة بعد الأذان',
                ),
                value: setting.iqamaEnabled,
                activeThumbColor: RafiqColors.emerald,
                onChanged: (value) =>
                    save(setting.copyWith(iqamaEnabled: value)),
              ),
            if (key.isObligatory && setting.iqamaEnabled)
              Row(
                children: [
                  const Expanded(child: Text('الإقامة بعد الأذان')),
                  TextButton(
                    onPressed: () async {
                      final picked = await _pickFromList<int>(
                        title: 'إقامة ${key.arabicName} بعد الأذان',
                        options: [
                          for (final minutes in _iqamaChoices)
                            (
                              value: minutes,
                              label: 'بعد $minutes دقيقة',
                              selected: minutes == setting.iqamaMinutes,
                            ),
                        ],
                      );
                      if (picked != null) {
                        await save(setting.copyWith(iqamaMinutes: picked));
                      }
                    },
                    child: Text('بعد ${setting.iqamaMinutes} دقيقة'),
                  ),
                ],
              ),
          ],
        ],
      ),
    );
  }

  // ------------------------------------------- حدود الصوت وعدم الإزعاج
  Widget _soundLimitsCard(PrayerSettings settings) {
    return Card(
      child: Column(
        children: [
          SwitchListTile(
            secondary: const Icon(Icons.do_not_disturb_off_outlined),
            title: const Text('الأذان يتجاوز «عدم الإزعاج»'),
            subtitle: const Text(
              'يحتاج سماح النظام الخاص. بدونه يحترم الأذان وضع عدم الإزعاج '
              'كما اخترته في هاتفك.',
            ),
            value: settings.bypassDoNotDisturb,
            activeThumbColor: RafiqColors.emerald,
            onChanged: (value) async {
              // E8: نحفظ الاختيار أولاً ثم نفتح صفحة النظام، ولا نبني
              // قناة التجاوز قبل المنح (النظام كان يتجاهل تجاوزها).
              // عند العودة يكتشف مراقب الاستئناف المنح فيُبنى بعده.
              await _update(settings.copyWith(bypassDoNotDisturb: value));
              if (value) {
                await NotificationService.instance
                    .requestNotificationPolicyAccess();
              }
              if (value) {
                _snack(
                  'إن لم تسمح لرفيق في صفحة النظام، لن يتجاوز الأذان عدم الإزعاج',
                );
              }
            },
          ),
          const Divider(height: 1),
          const ListTile(
            leading: Icon(Icons.volume_up_outlined),
            title: Text('مستوى الصوت بيد هاتفك'),
            subtitle: Text(
              'الأذان الكامل يتبع مستوى صوت «المنبه» في الهاتف، والتنبيه '
              'القصير يتبع صوت الإشعارات. أندرويد لا يسمح للتطبيق بتحديد '
              'مستوى صوت خاص لكل صلاة؛ يمكنك ضبط كل قناة من إعدادات '
              'الهاتف ← التطبيقات ← رفيق ← الإشعارات.',
            ),
          ),
        ],
      ),
    );
  }

  Widget _testCard() {
    return Card(
      child: Column(
        children: [
          const ListTile(
            leading: Icon(Icons.play_circle_outline),
            title: Text('اختبار فوري'),
            subtitle: Text('اسمع الصوت الآن كما سيصلك عند وقت الصلاة'),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    icon: const Icon(Icons.mosque_outlined),
                    label: const Text('أذان كامل الآن'),
                    onPressed: () async {
                      await NotificationService.instance.showTestNotification(
                        fullAdhan: true,
                      );
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.notifications_outlined),
                    label: const Text('تنبيه قصير الآن'),
                    onPressed: () async {
                      await NotificationService.instance.showTestNotification(
                        fullAdhan: false,
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _widgetCard() {
    return Card(
      child: Column(
        children: [
          const ListTile(
            leading: Icon(Icons.widgets_outlined),
            title: Text('ويدجت رفيق للصلاة'),
            subtitle: Text(
              'يعرض الصلاة القادمة ووقتها والمتبقي ومواقيت اليوم، '
              'ويتحدث عند فتح التطبيق وعند كل صلاة ودورياً بما يسمح به النظام.',
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton.icon(
                  icon: const Icon(Icons.add_to_home_screen_outlined),
                  label: const Text('إضافة الويدجت للشاشة الرئيسية'),
                  onPressed: () async {
                    final requested = await PrayerWidgetService.instance
                        .requestPin();
                    _snack(
                      requested
                          ? 'إن ظهرت نافذة الإضافة أكّدها'
                          : 'مشغّل هاتفك لا يدعم الإضافة من هنا',
                    );
                  },
                ),
                const SizedBox(height: 8),
                Text(
                  'إن لم تظهر نافذة: اضغط مطولاً على مكان فارغ في الشاشة '
                  'الرئيسية ← الويدجتات ← ابحث عن «رفيق» ← اسحب ويدجت '
                  'الصلاة لمكانه. يمكنك تكبيره بعد إضافته.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _batteryCard() {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Text(
          '• رفيق يجدول أذان $scheduleHorizonDays يوماً قادماً، ويعيد '
          'الجدولة عند كل فتح للتطبيق وتغيير إعدادات، وبعد إعادة تشغيل '
          'الهاتف تعيد الحزمة جدولة ما تبقى. افتح رفيق مرة كل أسبوعين '
          'على الأقل حتى لا ينتهي الأفق.\n\n'
          '• بعض الهواتف (شاومي وهواوي وسامسونج وغيرها) تقتل التطبيقات '
          'توفيراً للبطارية فتؤخر الأذان. استثنِ رفيق: إعدادات الهاتف ← '
          'البطارية ← رفيق ← «غير مقيد» أو «السماح بالعمل في الخلفية»، '
          'وتأكد أن الإشعارات والمنبهات الدقيقة مسموحة أعلاه.\n\n'
          '• جرّب بنفسك: اقفل الهاتف قبل صلاة بدقائق وتأكد أن الأذان '
          'يصل، وأعد تشغيل الهاتف وتأكد من الصلاة التالية. لا نعدك '
          'بعمل الخلفية على كل هاتف قبل تجربتك الفعلية.',
        ),
      ),
    );
  }
}

class _SyncStatusCard extends ConsumerStatefulWidget {
  const _SyncStatusCard({required this.syncAsync});

  final AsyncValue<PrayerSyncResult> syncAsync;

  @override
  ConsumerState<_SyncStatusCard> createState() => _SyncStatusCardState();
}

class _SyncStatusCardState extends ConsumerState<_SyncStatusCard> {
  Future<void> _grant() async {
    final service = NotificationService.instance;
    await service.requestNotificationsPermission();
    final permitted = await service.areNotificationsEnabled();
    if (!mounted) return;
    // E8: نفس مزوّد عرض الاستئناف، فلا حالة محلية قديمة تكذب لاحقاً.
    ref.read(notificationPermissionDisplayProvider.notifier).state = permitted;
    if (!permitted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'لم يُمنح الإذن. فعّل إشعارات رفيق من إعدادات الهاتف '
            'حتى يصلك الأذان.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final permittedDisplay = ref.watch(notificationPermissionDisplayProvider);
    return Card(
      color: RafiqColors.gold.withValues(alpha: 0.12),
      child: widget.syncAsync.when(
        loading: () => const ListTile(
          leading: Icon(Icons.schedule_outlined),
          title: Text('حالة جدولة الأذان'),
          subtitle: Text('جارٍ جدولة إشعارات الأيام القادمة…'),
        ),
        error: (_, __) => const ListTile(
          leading: Icon(Icons.schedule_outlined),
          title: Text('حالة جدولة الأذان'),
          subtitle: Text(
            'تعذرت الجدولة. تحقق من أذونات الإشعارات وحاول فتح '
            'الشاشة مجدداً.',
          ),
        ),
        data: (result) {
          final status = syncDisplayStatus(
            stoppedByUser: result.stoppedByUser,
            skippedDemoData: result.skippedDemoData,
            notificationsPermitted:
                permittedDisplay ?? result.notificationsPermitted,
            incomplete: result.incomplete,
            exactScheduling: result.exactScheduling,
          );
          final text = switch (status) {
            SyncDisplayStatus.stoppedByUser =>
              'الإشعارات متوقفة باختيارك. فعّل إشعارات الصلاة أو '
                  'تذكيرات الأذكار متى أردت عودة الأذان.',
            SyncDisplayStatus.demoData =>
              'المواقيت المعروضة تجريبية بسبب '
                  '${prayerFailureReason(result.failure)}، ولا مواقيت '
                  'محفوظة لهذا الموقع بعد. لم نلغِ أي أذان أو تذكير '
                  'مجدول سابق، وسيُحدَّث الجدول عند نجاح الجلب.',
            SyncDisplayStatus.permissionDenied =>
              'إذن الإشعارات غير ممنوح، والأذان لن يصلك حتى تمنح '
                  'الإذن — حتى لو كانت المنبهات مجدولة في النظام.',
            SyncDisplayStatus.incomplete =>
              result.missingCount > 0
                  ? 'المزامنة ناقصة: ثبت ${result.scheduledCount} من '
                        '${result.scheduledCount + result.missingCount} '
                        'إشعاراً. سنعيد المحاولة عند الفتح التالي، ولم '
                        'يُلغَ أي إشعار صالح قائم.'
                  : 'إشعارات الأذان مثبتة، لكن تنظيف إشعارات قديمة لم '
                        'يكتمل بعد. سنعيد المحاولة عند الفتح التالي.',
            SyncDisplayStatus.okExact =>
              'مجدول ${result.scheduledCount} إشعاراً لأيام قادمة '
                  'بجدولة دقيقة على الوقت، ويتجدد عند فتح التطبيق.',
            SyncDisplayStatus.okInexact =>
              'مجدول ${result.scheduledCount} إشعاراً لأيام قادمة '
                  'بجدولة تقريبية (إذن المنبهات الدقيقة غير ممنوح)، '
                  'ويتجدد عند فتح التطبيق.',
          };
          return ListTile(
            leading: const Icon(Icons.schedule_outlined),
            title: const Text('حالة جدولة الأذان'),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(text, style: theme.textTheme.bodyMedium),
                if (status == SyncDisplayStatus.permissionDenied)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: FilledButton(
                      onPressed: _grant,
                      child: const Text('منح إذن الإشعارات'),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
