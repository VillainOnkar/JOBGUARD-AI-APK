import 'package:flutter/material.dart';
import 'screens/login_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const JobScamDetectorApp());
}

class JobScamDetectorApp extends StatefulWidget {
  const JobScamDetectorApp({super.key});

  @override
  State<JobScamDetectorApp> createState() => _JobScamDetectorAppState();
}

class _JobScamDetectorAppState extends State<JobScamDetectorApp> {
  ThemeMode _themeMode = ThemeMode.system;

  void _toggleTheme() {
    setState(() {
      _themeMode =
          _themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'JobGuard AI',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1E3A8A),
          brightness: Brightness.light,
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0EA5E9),
          brightness: Brightness.dark,
        ),
      ),
      routes: {
        '/login': (context) => LoginScreen(onToggleTheme: _toggleTheme),
      },
      home: LoginScreen(onToggleTheme: _toggleTheme),
    );
  }
}
