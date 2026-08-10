import 'package:flutter/material.dart';
import 'screens/splash_screen.dart';

void main() {
  runApp(const ListenVisionApp());
}

class ListenVisionApp extends StatelessWidget {
  const ListenVisionApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ListenVision',
      debugShowCheckedModeBanner: false,

      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.blue,
        ),
        useMaterial3: true,
      ),

      home: const SplashScreen(),
    );
  }
}