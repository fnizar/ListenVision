import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:listenvision/controllers/guidance_controller.dart';
import 'package:listenvision/models/detection.dart';
import 'package:listenvision/services/audio_guidance_service.dart';
import 'package:listenvision/services/guidance_coordinator.dart';
import 'package:listenvision/widgets/navigation_overlay.dart';
import '../services/frontend_controller_test.dart' show TestSpeech;

void main() {
  testWidgets(
    'developer snapshot refreshes stable-object confidence without semantic speech',
    (tester) async {
      final speech = TestSpeech();
      final controller = GuidanceController(
        audio: AudioGuidanceService(
          engine: speech,
          now: () => DateTime.utc(2026),
        ),
      );
      controller.start();
      await controller.cameraReady();
      var normalNotifications = 0;
      controller.addListener(() => normalNotifications++);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          home: SingleChildScrollView(
            child: DeveloperGuidancePanel(controller: controller),
          ),
        ),
      );
      for (final confidence in [0.9, 0.71]) {
        final trace = controller.diagnostics.receiveFrame()!;
        final batch = const GuidanceCoordinator().createObservations(
          [
            Detection(
              className: 'chair',
              confidence: confidence,
              x: 0.5,
              y: 0.5,
              width: 0.2,
              height: 0.3,
            ),
          ],
          DateTime.utc(2026),
          480,
          720,
        );
        controller.acceptDecision(null, batch: batch, frame: trace);
        controller.diagnostics.finishFrame(trace);
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump();
        expect(
          find.textContaining('Confidence: ${(confidence * 100).round()}%'),
          findsOneWidget,
        );
      }
      expect(normalNotifications, 1);
      expect(speech.warnings, ['Chair ahead']);
      expect(find.bySemanticsLabel(RegExp('Confidence:')), findsNothing);
      expect(find.textContaining('Frame: 2'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      semantics.dispose();
      controller.dispose();
    },
  );
}
