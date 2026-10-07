import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'screens/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const ListenVisionApp());
}

class ListenVisionApp extends StatelessWidget {
  const ListenVisionApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'ListenVision',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: const ColorScheme.dark(
        primary: Color(0xFFFFD600),
        onPrimary: Colors.black,
        surface: Color(0xFF121212),
        onSurface: Colors.white,
      ),
      scaffoldBackgroundColor: const Color(0xFF121212),
      textTheme: const TextTheme(
        bodyLarge: TextStyle(fontSize: 22),
        bodyMedium: TextStyle(fontSize: 20),
        bodySmall: TextStyle(fontSize: 18),
        titleLarge: TextStyle(fontSize: 26),
        titleMedium: TextStyle(fontSize: 22),
        labelLarge: TextStyle(fontSize: 20),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 64),
          padding: const EdgeInsets.all(16),
          textStyle: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 64),
          padding: const EdgeInsets.all(16),
          textStyle: const TextStyle(fontSize: 20),
        ),
      ),
    ),
    home: const HomeScreen(),
  );
}
