import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:listenvision/main.dart';
import 'package:listenvision/screens/home_screen.dart';
import 'package:listenvision/screens/settings_screen.dart';
import 'package:listenvision/controllers/guidance_controller.dart';
import 'package:listenvision/services/audio_guidance_service.dart';
import 'services/frontend_controller_test.dart' show TestSpeech;

void main() {
  testWidgets(
    'camera-first mode keeps accessible Stop and health visible at large text',
    (tester) async {
      tester.view.physicalSize = const Size(400, 850);
      tester.view.devicePixelRatio = 1;
      tester.binding.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        tester.binding.platformDispatcher.clearTextScaleFactorTestValue();
      });
      final controller = GuidanceController(
        audio: AudioGuidanceService(engine: TestSpeech()),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            controller: controller,
            cameraBuilder: (_, debug) => const ColoredBox(
              color: Colors.black,
              key: ValueKey('test-camera'),
            ),
          ),
        ),
      );
      controller.start();
      await tester.pumpAndSettle();
      final preview = tester.getSize(find.byKey(const ValueKey('test-camera')));
      expect(preview.width, 400);
      expect(preview.height, greaterThan(425));
      expect(find.text('Temporal state: unknown'), findsNothing);
      expect(find.text('Stop Guidance'), findsOneWidget);
      expect(find.text('Confidence: unknown'), findsNothing);
      expect(find.text('Speech Settings'), findsNothing);
      expect(find.byType(FilledButton), findsOneWidget);
      expect(find.byType(OutlinedButton), findsNothing);
      expect(find.text('Starting guidance'), findsOneWidget);
      expect(find.text('Waiting for current guidance.'), findsOneWidget);
      expect(find.text('Processed FPS'), findsNothing);
      expect(
        tester
            .getSize(find.widgetWithText(FilledButton, 'Stop Guidance'))
            .height,
        greaterThanOrEqualTo(64),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );
  testWidgets('start opens camera mode and stop returns to setup', (
    tester,
  ) async {
    final speech = TestSpeech();
    final controller = GuidanceController(
      audio: AudioGuidanceService(engine: speech),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          controller: controller,
          cameraBuilder: (_, debug) => const ColoredBox(
            color: Colors.black,
            key: ValueKey('test-camera'),
          ),
        ),
      ),
    );
    expect(find.text('Start Guidance'), findsOneWidget);
    expect(find.byKey(const ValueKey('test-camera')), findsNothing);
    await tester.tap(find.text('Start Guidance'));
    await tester.pumpAndSettle();
    await controller.cameraReady();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('test-camera')), findsOneWidget);
    expect(find.text('Audio and feedback settings'), findsNothing);
    expect(find.text('Stop Guidance'), findsOneWidget);
    expect(find.text('Confidence: unknown'), findsNothing);
    expect(find.text('State: Camera active'), findsNothing);
    expect(find.text('No current obstacle warning.'), findsNothing);
    expect(speech.confirmations, contains('Guidance started'));
    await tester.tap(find.text('Stop Guidance'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('test-camera')), findsNothing);
    expect(find.text('Start Guidance'), findsOneWidget);
    expect(speech.confirmations, contains('Guidance stopped'));
    await controller.announceSetting('Speech rate normal');
    expect(speech.confirmations, contains('Speech rate normal'));
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });
  testWidgets('home has labelled, large manual and microphone controls', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(const ListenVisionApp());
    expect(find.text('ListenVision'), findsOneWidget);
    expect(find.text('Ready'), findsOneWidget);
    expect(
      find.bySemanticsLabel('System state: Ready. Camera off.'),
      findsOneWidget,
    );
    final start = find.widgetWithText(FilledButton, 'Start Guidance');
    expect(start, findsOneWidget);
    expect(tester.getSize(start).height, greaterThanOrEqualTo(64));
    expect(
      find.widgetWithText(OutlinedButton, 'Activate voice commands'),
      findsOneWidget,
    );
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    semantics.dispose();
  });

  testWidgets('dedicated settings remain accessible with large system text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 850);
    tester.view.devicePixelRatio = 1;
    tester.binding.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.binding.platformDispatcher.clearTextScaleFactorTestValue();
    });
    await tester.pumpWidget(const ListenVisionApp());
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Start Guidance'));
    expect(find.text('Start Guidance'), findsOneWidget);
    expect(find.text('Speech and voice'), findsNothing);
    await tester.ensureVisible(find.text('Settings'));
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.text('Speech and voice'), findsOneWidget);
    expect(find.text('Accessibility'), findsOneWidget);
    await tester.ensureVisible(find.text('Spoken guidance'));
    expect(find.text('Spoken guidance').hitTestable(), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Start Guidance'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
