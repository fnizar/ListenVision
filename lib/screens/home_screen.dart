import 'package:flutter/material.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          "ListenVision",
        ),
        centerTitle: true,
      ),

      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,

          children: [

            const Icon(
              Icons.camera_alt,
              size: 90,
              color: Colors.blue,
            ),

            const SizedBox(height: 30),

            const Text(
              "Ready to Assist",
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 15),

            const Text(
              "Detect obstacles and receive\nreal-time audio guidance",
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
              ),
            ),

            const SizedBox(height: 40),

            ElevatedButton(
              onPressed: () {
                // Camera detection will be added here later
              },

              child: const Text(
                "Start Detection",
              ),
            ),

          ],
        ),
      ),
    );
  }
}