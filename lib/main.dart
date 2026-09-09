import 'package:flutter/material.dart';
import 'screens/splash_screen.dart';
import 'screens/camera_screen.dart';
import 'services/model_service.dart';
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final modelService = ModelService();

try {
  await modelService.loadModel();

  modelService.printModelInfo();

  debugPrint('YOLO model loaded successfully');
} catch (e) {
  debugPrint('YOLO model failed to load: $e');
}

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

      home: const CameraScreen(),
    );
  }
}