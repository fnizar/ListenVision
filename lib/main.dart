import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/home_screen.dart';
import 'theme/listenvision_theme.dart';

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
    theme: ListenVisionTheme.build(),
    home: const HomeScreen(),
  );
}
