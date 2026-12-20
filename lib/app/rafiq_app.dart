import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/ramadan/ramadan_screen.dart';
import '../features/settings/settings_screen.dart';
import 'router.dart';
import 'theme/app_theme.dart';

/// حالة الوضع الداكن/الفاتح (Riverpod بسيطة في المرحلة الأولى).
final themeModeProvider = StateProvider<ThemeMode>((ref) => ThemeMode.system);

class RafiqApp extends ConsumerWidget {
  const RafiqApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    return MaterialApp(
      title: 'Rafiq – رفيق',
      debugShowCheckedModeBanner: false,
      // عربي افتراضياً وRTL كامل.
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: RafiqTheme.light(),
      darkTheme: RafiqTheme.dark(),
      themeMode: themeMode,
      home: const RafiqShell(),
      routes: {
        SettingsScreen.routeName: (_) => const SettingsScreen(),
        RamadanScreen.routeName: (_) => const RamadanScreen(),
      },
    );
  }
}
