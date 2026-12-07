import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ui/home_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const InzaaAiApp());
}

class InzaaAiApp extends StatefulWidget {
  const InzaaAiApp({super.key});

  @override
  State<InzaaAiApp> createState() => _InzaaAiAppState();
}

class _InzaaAiAppState extends State<InzaaAiApp> {
  static const _kThemeKey = 'inzaa_dark_mode';
  bool _isDarkMode = false;

  @override
  void initState() {
    super.initState();
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() => _isDarkMode = prefs.getBool(_kThemeKey) ?? false);
  }

  Future<void> _toggleTheme() async {
    final next = !_isDarkMode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kThemeKey, next);
    if (!mounted) return;
    setState(() => _isDarkMode = next);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'INZAA AI',
      debugShowCheckedModeBanner: false,
      themeMode: _isDarkMode ? ThemeMode.dark : ThemeMode.light,
      theme: ThemeData(
        pageTransitionsTheme: const PageTransitionsTheme(builders: {TargetPlatform.android: CupertinoPageTransitionsBuilder()}),
        filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(0, 50), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)))),
        useMaterial3: true,
        colorScheme: const ColorScheme.light(primary: Color(0xFF111111), onPrimary: Colors.white, surface: Colors.white, onSurface: Color(0xFF111111), outlineVariant: Color(0xFFE5E7EB)),
        brightness: Brightness.light,
        scaffoldBackgroundColor: const Color(0xFFFFFFFF),
      ),
      darkTheme: ThemeData(
        pageTransitionsTheme: const PageTransitionsTheme(builders: {TargetPlatform.android: CupertinoPageTransitionsBuilder()}),
        filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(0, 50), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)))),
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF0E7C66),
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0E1216),
      ),
      home: HomeScreen(
        isDarkMode: _isDarkMode,
        onToggleTheme: _toggleTheme,
      ),
    );
  }
}
