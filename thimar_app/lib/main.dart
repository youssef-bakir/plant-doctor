import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'screens/account_screen.dart';
import 'screens/chat_screen.dart';
import 'screens/diagnose_screen.dart';
import 'screens/home_screen.dart';
import 'screens/services_screen.dart';
import 'services/api.dart';
import 'theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ThimarApi.instance.init();
  runApp(const ThimarApp());
}

class ThimarApp extends StatefulWidget {
  const ThimarApp({super.key});

  @override
  State<ThimarApp> createState() => _ThimarAppState();
}

class _ThimarAppState extends State<ThimarApp> {
  bool _isDark = false;

  void _toggleTheme() => setState(() => _isDark = !_isDark);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ثمار',
      debugShowCheckedModeBanner: false,
      theme: ThimarTheme.light(),
      darkTheme: ThimarTheme.dark(),
      themeMode: _isDark ? ThemeMode.dark : ThemeMode.light,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: ThimarShell(isDark: _isDark, onToggleTheme: _toggleTheme),
    );
  }
}

class ThimarShell extends StatefulWidget {
  final bool isDark;
  final VoidCallback onToggleTheme;
  const ThimarShell({super.key, required this.isDark, required this.onToggleTheme});

  @override
  State<ThimarShell> createState() => _ThimarShellState();
}

class _ThimarShellState extends State<ThimarShell> {
  int _index = 0;

  void _go(int i) => setState(() => _index = i);

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(onNavigate: _go),
      const DiagnoseScreen(),
      const ChatScreen(),
      const ServicesScreen(),
      AccountScreen(isDark: widget.isDark, onToggleTheme: widget.onToggleTheme),
    ];

    return Scaffold(
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _go,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'الرئيسية',
          ),
          NavigationDestination(
            icon: Icon(Icons.document_scanner_outlined),
            selectedIcon: Icon(Icons.document_scanner),
            label: 'تشخيص',
          ),
          NavigationDestination(
            icon: Icon(Icons.smart_toy_outlined),
            selectedIcon: Icon(Icons.smart_toy),
            label: 'المساعد',
          ),
          NavigationDestination(
            icon: Icon(Icons.grid_view_outlined),
            selectedIcon: Icon(Icons.grid_view),
            label: 'الخدمات',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'حسابي',
          ),
        ],
      ),
    );
  }
}
