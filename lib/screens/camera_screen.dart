import 'package:flutter/material.dart';
import '../services/camera_service.dart';
import 'package:camera/camera.dart';

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}


class _CameraScreenState extends State<CameraScreen> {

  final CameraService cameraService = CameraService();

  @override
  void initState() {
    super.initState();
    initializeCamera();
  }


  Future<void> initializeCamera() async {
    await cameraService.initializeCamera();

    setState(() {});
  }


  @override
  Widget build(BuildContext context) {

    final controller = cameraService.controller;

    if (controller == null ||
        !controller.value.isInitialized) {

      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }


    return Scaffold(
      appBar: AppBar(
        title: const Text("ListenVision Camera"),
      ),

      body: CameraPreview(controller),
    );
  }


  @override
  void dispose() {
    cameraService.disposeCamera();
    super.dispose();
  }
}