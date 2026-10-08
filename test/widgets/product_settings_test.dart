import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:listenvision/screens/home_screen.dart';
import 'package:listenvision/controllers/guidance_controller.dart';
import 'package:listenvision/services/audio_guidance_service.dart';
import '../services/frontend_controller_test.dart' show TestSpeech;

void main() {
  testWidgets(
    'normal mode defaults to clean camera; developer mode is explicit',
    (tester) async {
      final controller = GuidanceController(
        audio: AudioGuidanceService(engine: TestSpeech()),
      );
      var diagnosticPaint = true;
      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            controller: controller,
            cameraBuilder: (_, debug) {
              diagnosticPaint = debug;
              return const ColoredBox(color: Colors.black);
            },
          ),
        ),
      );
      controller.start();
      await tester.pumpAndSettle();
      expect(diagnosticPaint, isFalse);
      expect(find.text('Developer diagnostics'), findsNothing);
      await tester.tap(find.text('Stop Guidance'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Developer tools'));
      await tester.tap(find.text('Developer tools'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Developer mode'));
      await tester.tap(find.text('Developer mode'));
      await tester.pumpAndSettle();
      controller.start();
      await tester.pumpAndSettle();
      expect(diagnosticPaint, isTrue);
      expect(find.text('Developer diagnostics'), findsOneWidget);
      expect(find.text('Temporal state: unknown'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );

  testWidgets(
    'haptic setting uses existing controller and spoken confirmation',
    (tester) async {
      final speech = TestSpeech();
      final controller = GuidanceController(
        audio: AudioGuidanceService(engine: speech),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            controller: controller,
            cameraBuilder: (_, debug) => const SizedBox(),
          ),
        ),
      );
      await tester.ensureVisible(find.text('Haptic feedback'));
      await tester.tap(find.text('Haptic feedback'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Haptic warnings enabled'));
      await tester.tap(find.text('Haptic warnings enabled'));
      await tester.pumpAndSettle();
      expect(controller.hapticEnabled, isTrue);
      expect(speech.confirmations, contains('Haptic warnings enabled'));
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );
}
