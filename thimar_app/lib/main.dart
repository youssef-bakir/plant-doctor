import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'l10n.dart';
import 'screens/account_screen.dart';
import 'screens/chat_screen.dart';
import 'screens/consultations_screen.dart';
import 'screens/diagnose_screen.dart';
import 'screens/home_screen.dart';
import 'screens/services_hub_screen.dart';
import 'screens/splash_screen.dart';
import 'services/api.dart';
import 'theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
  ));
  final prefs = await SharedPreferences.getInstance();
  final lang = prefs.getString('thimar_lang') ?? 'ar';
  final isDark = prefs.getBool('thimar_dark') ?? false;
  await ThimarApi.instance.init();
  runApp(ThimarApp(initialIsAr: lang != 'en', initialIsDark: isDark));
}

class ThimarApp extends StatefulWidget {
  final bool initialIsAr;
  final bool initialIsDark;
  const ThimarApp({super.key, required this.initialIsAr, required this.initialIsDark});

  @override
  State<ThimarApp> createState() => _ThimarAppState();
}

class _ThimarAppState extends State<ThimarApp> {
  late bool _isAr;
  late bool _isDark;
  bool _showSplash = true;

  @override
  void initState() {
    super.initState();
    _isAr = widget.initialIsAr;
    _isDark = widget.initialIsDark;
  }

  Future<void> _toggleTheme() async {
    setState(() => _isDark = !_isDark);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('thimar_dark', _isDark);
  }

  Future<void> _toggleLang() async {
    setState(() => _isAr = !_isAr);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('thimar_lang', _isAr ? 'ar' : 'en');
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: _isAr ? 'ثمار' : 'Thimar',
      debugShowCheckedModeBanner: false,
      theme: ThimarTheme.light(),
      darkTheme: ThimarTheme.dark(),
      themeMode: _isDark ? ThemeMode.dark : ThemeMode.light,
      locale: Locale(_isAr ? 'ar' : 'en'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 420),
        child: _showSplash
            ? SplashScreen(
                key: const ValueKey('splash'),
                onFinished: () => setState(() => _showSplash = false),
              )
            : ThimarShell(
                key: const ValueKey('shell'),
                isAr: _isAr,
                isDark: _isDark,
                onToggleTheme: _toggleTheme,
                onToggleLang: _toggleLang,
              ),
      ),
    );
  }
}

class ThimarShell extends StatefulWidget {
  final bool isAr;
  final bool isDark;
  final VoidCallback onToggleTheme;
  final VoidCallback onToggleLang;
  const ThimarShell({
    super.key,
    required this.isAr,
    required this.isDark,
    required this.onToggleTheme,
    required this.onToggleLang,
  });

  @override
  State<ThimarShell> createState() => _ThimarShellState();
}

class _ThimarShellState extends State<ThimarShell> {
  int _index = 0;

  void _go(int i) => setState(() => _index = i);

  void _openAssistant() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ChatScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = ThimarL10n(widget.isAr);
    final role = (ThimarApi.instance.currentUser?['role'] ?? 'farmer').toString();

    final lastLabel = role == 'admin'
        ? l10n.navAdmin
        : role == 'engineer'
            ? l10n.navEngineer
            : l10n.navAccount;
    final lastIcon = role == 'admin'
        ? Icons.admin_panel_settings_outlined
        : role == 'engineer'
            ? Icons.engineering_outlined
            : Icons.person_outline_rounded;
    final lastSelectedIcon = role == 'admin'
        ? Icons.admin_panel_settings_rounded
        : role == 'engineer'
            ? Icons.engineering_rounded
            : Icons.person_rounded;

    final pages = [
      HomeScreen(isAr: widget.isAr, onToggleLang: widget.onToggleLang, onNavigate: _go),
      const DiagnoseScreen(),
      ConsultationsScreen(isAr: widget.isAr, onNavigate: _go),
      ServicesHubScreen(isAr: widget.isAr, onSwitchTab: _go),
      AccountScreen(
        isDark: widget.isDark,
        isAr: widget.isAr,
        onToggleTheme: widget.onToggleTheme,
        onToggleLang: widget.onToggleLang,
        onUserChanged: () => setState(() {}),
      ),
    ];

    return Scaffold(
      body: IndexedStack(index: _index, children: pages),
      floatingActionButton: _index == 0
          ? FloatingActionButton.extended(
              backgroundColor: ThimarTheme.emerald,
              foregroundColor: Colors.white,
              onPressed: _openAssistant,
              icon: const Icon(Icons.smart_toy_rounded),
              label: Text(widget.isAr ? 'اسأل ثمار' : 'Ask AI', style: const TextStyle(fontWeight: FontWeight.w700)),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _go,
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            selectedIcon: const Icon(Icons.home_rounded),
            label: l10n.navHome,
          ),
          NavigationDestination(
            icon: const Icon(Icons.document_scanner_outlined),
            selectedIcon: const Icon(Icons.document_scanner_rounded),
            label: l10n.navDiagnose,
          ),
          NavigationDestination(
            icon: const Icon(Icons.support_agent_outlined),
            selectedIcon: const Icon(Icons.support_agent_rounded),
            label: widget.isAr ? 'الاستشارات' : 'Consults',
          ),
          NavigationDestination(
            icon: const Icon(Icons.grid_view_outlined),
            selectedIcon: const Icon(Icons.grid_view_rounded),
            label: l10n.navServices,
          ),
          NavigationDestination(
            icon: Icon(lastIcon),
            selectedIcon: Icon(lastSelectedIcon),
            label: lastLabel,
          ),
        ],
      ),
    );
  }
}
