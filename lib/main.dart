import 'package:flutter/material.dart';

import 'ui/home_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const InzaaAiApp());
}

class InzaaAiApp extends StatelessWidget {
  const InzaaAiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'INZAA AI',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF0E7C66),
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0E1216),
      ),
      home: const HomeScreen(),
    );
  }
}
