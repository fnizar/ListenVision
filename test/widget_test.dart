import 'package:listenvision/screens/home_screen.dart';
import 'package:listenvision/controllers/guidance_controller.dart';
import 'package:listenvision/services/audio_guidance_service.dart';
import 'services/frontend_controller_test.dart' show TestSpeech;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:listenvision/main.dart';

void main() {
  testWidgets('start shows only full camera and stop; stop returns home', (
    tester,
  ) async {
    final controller = GuidanceController(
      audio: AudioGuidanceService(engine: TestSpeech()),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          controller: controller,
          cameraBuilder: (_) => const ColoredBox(
            color: Colors.black,
            key: ValueKey('test-camera'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Start Guidance'));
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byKey(const ValueKey('test-camera'))),
      tester.view.physicalSize / tester.view.devicePixelRatio,
    );
    expect(find.byType(Text), findsOneWidget);
    expect(find.text('Stop Guidance'), findsOneWidget);
    expect(find.byType(ExpansionTile), findsNothing);
    expect(find.byType(OutlinedButton), findsNothing);
    expect(
      tester.getSize(find.widgetWithText(FilledButton, 'Stop Guidance')).height,
      greaterThanOrEqualTo(64),
    );
    await tester.tap(find.text('Stop Guidance'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('test-camera')), findsNothing);
    expect(find.text('Start Guidance'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });
  testWidgets('home has labelled, large manual and microphone controls', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(const ListenVisionApp());
    expect(find.text('ListenVision'), findsOneWidget);
    expect(find.text('State: Ready'), findsOneWidget);
    expect(find.bySemanticsLabel('System state: Ready'), findsOneWidget);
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

  testWidgets('home scrolls with large text and exposes feedback settings', (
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
    await tester.ensureVisible(find.text('Audio and feedback settings'));
    await tester.tap(find.text('Audio and feedback settings'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Speech enabled'));
    expect(find.text('Speech enabled'), findsOneWidget);
    expect(find.text('Haptic warning'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
