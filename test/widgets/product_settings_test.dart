import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:listenvision/screens/home_screen.dart';
import 'package:listenvision/screens/settings_screen.dart';
import 'package:listenvision/widgets/developer_readout.dart';
import 'package:listenvision/controllers/guidance_controller.dart';
import 'package:listenvision/services/audio_guidance_service.dart';
import '../services/frontend_controller_test.dart'
    show TestSpeech, TestRecognizer;

void main() {
  testWidgets(
    'open settings command stops the camera and opens the Settings route',
    (tester) async {
      final speech = TestSpeech();
      final recognizer = TestRecognizer();
      final controller = GuidanceController(
        audio: AudioGuidanceService(engine: speech),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            controller: controller,
            voiceEngine: recognizer,
            cameraBuilder: (_, debug) => const ColoredBox(color: Colors.black),
          ),
        ),
      );
      controller.start();
      await controller.cameraReady();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Activate voice commands'));
      await tester.pump();
      recognizer.result.complete('open settings');
      await tester.pumpAndSettle();
      expect(controller.cameraRequested, isFalse);
      expect(speech.confirmations, contains('Settings opened.'));
      expect(find.text('Start Guidance'), findsNothing);
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Speech and voice')).dy,
        inInclusiveRange(
          0,
          tester.view.physicalSize.height / tester.view.devicePixelRatio,
        ),
      );
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );
  testWidgets(
    'voice selection opens Android TTS settings through the UI boundary',
    (tester) async {
      const channel = MethodChannel('listenvision/voice_commands');
      final calls = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        calls.add(call.method);
        return null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      final speech = TestSpeech();
      final controller = GuidanceController(
        audio: AudioGuidanceService(engine: speech),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            controller: controller,
            voiceEngine: TestRecognizer(),
            cameraBuilder: (_, debug) => const SizedBox(),
          ),
        ),
      );
      await _openSettings(tester);
      await tester.tap(find.text('Preview speech'));
      await tester.pumpAndSettle();
      expect(
        speech.confirmations,
        contains('This is a sample of ListenVision guidance.'),
      );
      await tester.ensureVisible(find.text('Choose Android voice'));
      await tester.tap(find.text('Choose Android voice'));
      await tester.pumpAndSettle();
      expect(calls, contains('openVoiceSettings'));
      expect(speech.confirmations, contains('Opening voice selection.'));
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );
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
      expect(find.byType(DeveloperReadout), findsNothing);
      await tester.tap(find.text('Stop Guidance'));
      await tester.pumpAndSettle();
      await _openSettings(tester);
      await tester.ensureVisible(find.text('Show camera diagnostics'));
      await tester.tap(find.text('Show camera diagnostics'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      controller.start();
      await tester.pumpAndSettle();
      expect(diagnosticPaint, isTrue);
      expect(find.byType(DeveloperReadout), findsOneWidget);
      expect(find.text('Show diagnostics'), findsOneWidget);
      await tester.tap(find.text('Show diagnostics'));
      await tester.pumpAndSettle();
      expect(find.textContaining('No current selection'), findsOneWidget);
      expect(find.text('Stop Guidance').hitTestable(), findsOneWidget);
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
      await _openSettings(tester);
      await tester.ensureVisible(find.text('Haptic warnings enabled'));
      await tester.tap(find.text('Haptic warnings enabled'));
      await tester.pumpAndSettle();
      expect(controller.hapticEnabled, isTrue);
      expect(speech.confirmations, contains('Haptic feedback enabled.'));
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );
}

Future<void> _openSettings(WidgetTester tester) async {
  final settings = find.text('Settings');
  await tester.ensureVisible(settings);
  await tester.tap(settings);
  await tester.pumpAndSettle();
  expect(find.byType(SettingsScreen), findsOneWidget);
}
