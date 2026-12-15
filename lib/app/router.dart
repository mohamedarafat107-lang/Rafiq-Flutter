import 'package:flutter/material.dart';

import '../features/azkar/azkar_screen.dart';
import '../features/home/home_screen.dart';
import '../features/prayer/prayer_screen.dart';
import '../features/qibla/qibla_screen.dart';
import '../features/quran/quran_screen.dart';

/// تنقّل رفيق الأساسي: شريط سفلي 5 تبويبات.
/// الإعدادات تُفتح من أيقونة الترس في الشريط العلوي (ليست تبويباً سادساً).
class RafiqShell extends StatefulWidget {
  const RafiqShell({super.key});

  @override
  State<RafiqShell> createState() => _RafiqShellState();
}

class _RafiqShellState extends State<RafiqShell> {
  int _index = 0;

  static const _screens = <Widget>[
    HomeScreen(),
    PrayerScreen(),
    QuranScreen(),
    AzkarScreen(),
    QiblaScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _index, children: _screens),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'الرئيسية',
          ),
          NavigationDestination(
            icon: Icon(Icons.mosque_outlined),
            selectedIcon: Icon(Icons.mosque),
            label: 'الصلاة',
          ),
          NavigationDestination(
            icon: Icon(Icons.menu_book_outlined),
            selectedIcon: Icon(Icons.menu_book),
            label: 'القرآن',
          ),
          NavigationDestination(
            icon: Icon(Icons.favorite_outline),
            selectedIcon: Icon(Icons.favorite),
            label: 'الأذكار',
          ),
          NavigationDestination(
            icon: Icon(Icons.explore_outlined),
            selectedIcon: Icon(Icons.explore),
            label: 'القبلة',
          ),
        ],
      ),
    );
  }
}
