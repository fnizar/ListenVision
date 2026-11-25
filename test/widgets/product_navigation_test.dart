import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:listenvision/controllers/guidance_controller.dart';
import 'package:listenvision/main.dart';
import 'package:listenvision/screens/help_screen.dart';
import 'package:listenvision/screens/home_screen.dart';
import 'package:listenvision/screens/settings_screen.dart';
import 'package:listenvision/services/audio_guidance_service.dart';
import 'package:listenvision/services/settings_preferences.dart';
import 'package:listenvision/services/tiered_priority_service.dart';

import '../services/frontend_controller_test.dart'
    show TestRecognizer, TestSpeech;

Future<void> _tapText(WidgetTester tester, String text) async {
  final label = find.text(text);
  await tester.ensureVisible(label);
  await tester.tap(label);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('default Home composes the tiered policy for live guidance', (
    tester,
  ) async {
    const tts = MethodChannel('flutter_tts');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(tts, (_) async => 1);
    addTearDown(() => messenger.setMockMethodCallHandler(tts, null));
    GuidanceController? active;
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          cameraBuilder: (controller, _) {
            active = controller;
            return const SizedBox.expand();
          },
        ),
      ),
    );
    await _tapText(tester, 'Start Guidance');
    expect(active?.priorityPolicy, isA<TieredPriorityPolicy>());
    await _tapText(tester, 'Stop Guidance');
    expect(find.text('Camera off.'), findsOneWidget);
  });

  testWidgets('Help lists implemented commands and mobility limitations', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();

    await tester.pumpWidget(const ListenVisionApp());

    await _tapText(tester, 'Help and commands');
    expect(find.byType(HelpScreen), findsOneWidget);
    expect(find.byTooltip('Activate voice commands'), findsOneWidget);
    expect(find.text('Start guidance'), findsOneWidget);
    expect(find.text('Stop guidance'), findsOneWidget);
    expect(find.text('Open settings'), findsOneWidget);
    expect(find.text('Repeat'), findsOneWidget);
    expect(
      find.textContaining('supplementary obstacle-awareness aid'),
      findsOneWidget,
    );
    expect(find.textContaining('guide dog'), findsOneWidget);
    expect(find.textContaining('safe walking route'), findsOneWidget);
    expect(find.textContaining('Pause guidance'), findsNothing);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Start Guidance'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('Back from Settings cancels a pending voice command', (
    tester,
  ) async {
    final recognizer = _CountingRecognizer();
    final guidance = GuidanceController(
      audio: AudioGuidanceService(engine: TestSpeech()),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          controller: guidance,
          voiceEngine: recognizer,
          cameraBuilder: (_, _) => const SizedBox.expand(),
        ),
      ),
    );
    await _tapText(tester, 'Settings');
    await tester.tap(find.byTooltip('Activate voice commands'));
    await tester.pumpAndSettle();
    expect(recognizer.calls, 1);
    expect(find.byTooltip('Cancel voice command'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(recognizer.cancellations, 1);
    recognizer.result.complete('Start guidance');
    await tester.pumpAndSettle();
    expect(guidance.cameraRequested, isFalse);
    expect(find.text('Start Guidance'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    guidance.dispose();
  });

  testWidgets('Android settings persist without opening camera or microphone', (
    tester,
  ) async {
    const channel = MethodChannel('listenvision/preferences');
    final messenger = tester.binding.defaultBinaryMessenger;
    Map<Object?, Object?>? stored;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'load') return stored;
      expect(call.method, 'save');
      stored = Map<Object?, Object?>.of(call.arguments as Map);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    var cameraBuilds = 0;
    Future<void> launch(
      GuidanceController guidance,
      TestRecognizer recognizer,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            controller: guidance,
            voiceEngine: recognizer,
            settingsStore: const SettingsStore(),
            cameraBuilder: (_, _) {
              cameraBuilds++;
              return const SizedBox.expand();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    final first = GuidanceController(
      audio: AudioGuidanceService(engine: TestSpeech()),
    );
    await launch(first, TestRecognizer());
    await _tapText(tester, 'Settings');
    final slider = find.byType(Slider);
    await tester.ensureVisible(slider);
    final rate = tester.widget<Slider>(slider);
    rate.onChanged!(0.65);
    rate.onChangeEnd!(0.65);
    await tester.pumpAndSettle();
    await _tapText(tester, 'Haptic warnings enabled');
    await _tapText(tester, 'Larger text');
    await _tapText(tester, 'Voice commands enabled');
    await _tapText(tester, 'Speech enabled');
    await _tapText(tester, 'Show camera diagnostics');
    expect(stored, containsPair('speechRate', 0.65));
    expect(stored, containsPair('speechEnabled', false));
    expect(stored, containsPair('hapticsEnabled', true));
    expect(stored, containsPair('largeText', true));
    expect(stored, containsPair('voiceEnabled', false));
    expect(stored, isNot(contains('developerMode')));
    await tester.pumpWidget(const SizedBox());
    first.dispose();

    final secondSpeech = TestSpeech();
    final second = GuidanceController(
      audio: AudioGuidanceService(engine: secondSpeech),
    );
    final recognizer = _CountingRecognizer();
    await launch(second, recognizer);
    expect(cameraBuilds, 0);
    expect(recognizer.calls, 0);
    expect(second.cameraRequested, isFalse);
    expect(secondSpeech.confirmations, isEmpty);
    expect(second.audioSettings.speechRate, 0.65);
    expect(second.audioSettings.speechEnabled, isFalse);
    expect(second.hapticEnabled, isTrue);
    final start = tester.element(find.text('Start Guidance'));
    expect(MediaQuery.textScalerOf(start).scale(20), greaterThanOrEqualTo(26));
    expect(
      find.text('Voice commands are off. Enable them in Settings.'),
      findsOneWidget,
    );
    await _tapText(tester, 'Settings');
    expect(find.byType(SettingsScreen), findsOneWidget);
    final developer = find.widgetWithText(
      SwitchListTile,
      'Show camera diagnostics',
    );
    expect(tester.widget<SwitchListTile>(developer).value, isFalse);
    expect(tester.widget<Slider>(slider).value, 0.65);
    await tester.pumpWidget(const SizedBox());
    second.dispose();
  });
}

class _CountingRecognizer extends TestRecognizer {
  int calls = 0;

  @override
  Future<String?> listen() {
    calls++;
    return super.listen();
  }
}
