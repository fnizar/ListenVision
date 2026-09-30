import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'screens/camera_screen.dart';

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
        theme: ThemeData(colorSchemeSeed: Colors.blue, useMaterial3: true),
        home: const CameraScreen(),
      );
}
