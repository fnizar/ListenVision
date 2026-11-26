import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:listenvision/controllers/guidance_controller.dart';
import 'package:listenvision/screens/home_screen.dart';
import 'package:listenvision/screens/tutorial_screen.dart';
import 'package:listenvision/services/audio_guidance_service.dart';
import 'package:listenvision/services/tutorial_service.dart';
import 'package:listenvision/services/voice_command_service.dart';
import 'package:listenvision/theme/listenvision_theme.dart';

import '../services/frontend_controller_test.dart' show TestSpeech;

const _historyChannel = MethodChannel('listenvision/accessibility');

void main() {
  testWidgets(
    'first launch offers four stages and completion survives reopening',
    (tester) async {
      final flow = _Fixture(tester);
      await flow.openHome();
      expect(find.byType(TutorialScreen), findsOneWidget);
      expect(find.text('Welcome to ListenVision'), findsOneWidget);
      expect(flow.history, isNull);
      for (final title in [
        'Use your voice',
        'Hold the rear camera forward',
        'You’re ready to begin',
      ]) {
        await flow.tap('Continue');
        expect(find.text(title), findsOneWidget);
      }
      await flow.tap('Open app');
      expect(flow.history, 'completed');
      expect(find.text('Camera off.'), findsOneWidget);
      expect(flow.guidance.cameraRequested, isFalse);
      expect(flow.recognizer.turns, 0);

      await flow.openHome();
      expect(find.byType(TutorialScreen), findsNothing);
      expect(find.text('Start Guidance'), findsOneWidget);
      await flow.tap('Help and commands');
      await flow.tap('Replay tutorial');
      expect(find.text('Welcome to ListenVision'), findsOneWidget);
      expect(flow.guidance.cameraRequested, isFalse);
      await flow.close();
    },
  );

  testWidgets('manual Skip persists and bypasses microphone permission', (
    tester,
  ) async {
    final flow = _Fixture(tester);
    await flow.openHome();
    await flow.tap('Skip');
    expect(flow.history, 'skipped');
    expect(flow.recognizer.turns, 0);
    expect(find.text('Camera off.'), findsOneWidget);
    await flow.openHome();
    expect(find.byType(TutorialScreen), findsNothing);
    await flow.close();
  });

  testWidgets('spoken Skip persists in one explicit turn', (tester) async {
    final flow = _Fixture(tester);
    await flow.openHome();
    await flow.tap('Voice commands');
    expect(flow.recognizer.turns, 1);
    flow.recognizer.pending!.complete('Skip, please');
    await tester.pumpAndSettle();
    expect(find.byType(TutorialScreen), findsOneWidget);
    expect(find.textContaining('Command not recognised'), findsOneWidget);
    await flow.tap('Voice commands');
    flow.recognizer.pending!.complete('Skip tutorial');
    await tester.pumpAndSettle();
    expect(flow.history, 'skipped');
    expect(flow.recognizer.turns, 2);
    expect(find.text('Camera off.'), findsOneWidget);
    await flow.close();
  });

  testWidgets(
    'voice starts after speech stops and releases capture before Continue or Replay',
    (tester) async {
      final flow = _Fixture(tester);
      await flow.openHome();
      flow.narrator.onStarted!.call();
      await tester.pump(const Duration(milliseconds: 15));
      expect(find.text('Narrating step 1'), findsOneWidget);

      final quietGate = Completer<bool>();
      flow.narrator.stopGate = quietGate;
      await tester.ensureVisible(find.text('Voice commands'));
      await tester.tap(find.text('Voice commands'));
      await tester.pump();
      expect(flow.events, ['speak', 'speech stop']);
      expect(flow.recognizer.turns, 0);
      quietGate.complete(true);
      await tester.pumpAndSettle();
      expect(flow.events.last, 'mic open');

      final releaseGate = Completer<void>();
      flow.recognizer.cancelGate = releaseGate;
      flow.recognizer.pending!.complete('Continue');
      await tester.pump();
      expect(flow.events.last, 'mic close');
      expect(find.text('Welcome to ListenVision'), findsOneWidget);
      releaseGate.complete();
      await tester.pumpAndSettle();
      expect(find.text('Use your voice'), findsOneWidget);
      expect(flow.events.last, 'speak');

      await flow.tap('Voice commands');
      flow.recognizer.pending!.complete('Replay');
      await tester.pumpAndSettle();
      expect(flow.events.sublist(flow.events.length - 4), [
        'speech stop',
        'mic open',
        'mic close',
        'speak',
      ]);
      expect(find.text('Step 2 of 4'), findsOneWidget);
      expect(flow.recognizer.turns, 2);
      await flow.close();
    },
  );

  testWidgets(
    'permission denial and unavailable narration leave usable controls',
    (tester) async {
      final flow = _Fixture(tester);
      flow.narrator.startUnavailable = true;
      await flow.openHome();
      expect(find.textContaining('Narration unavailable'), findsOneWidget);
      await flow.tap('Voice commands');
      flow.recognizer.pending!.completeError(
        PlatformException(code: 'microphone_denied'),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Microphone permission denied'),
        findsOneWidget,
      );
      await flow.tap('Continue');
      expect(find.text('Use your voice'), findsOneWidget);
      await flow.tap('Skip');
      expect(find.text('Start Guidance'), findsOneWidget);
      await flow.close();
    },
  );

  testWidgets('all tutorial controls are visible on step three at 160%', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 892);
    tester.view.devicePixelRatio = 1;
    tester.binding.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.binding.platformDispatcher.clearTextScaleFactorTestValue();
    });
    final semantics = tester.ensureSemantics();
    final flow = _Fixture(tester, reduceMotion: true);
    await flow.openHome();
    await flow.tap('Continue');
    await flow.tap('Continue');
    flow.narrator.onStarted!.call();
    await tester.pumpAndSettle();
    expect(find.text('Step 3 of 4'), findsOneWidget);
    for (final label in [
      'Replay',
      'Pause',
      'Voice commands',
      'Skip',
      'Continue',
    ]) {
      final button = find.ancestor(
        of: find.text(label),
        matching: find.byWidgetPredicate(
          (widget) => widget is ButtonStyleButton,
        ),
      );
      expect(button.hitTestable(), findsOneWidget);
      expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
      expect(find.bySemanticsLabel(label).hitTestable(), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
    await flow.close();
    semantics.dispose();
  });

  testWidgets(
    'large text, motion reduction and TalkBack labels match tutorial controls',
    (tester) async {
      tester.view.physicalSize = const Size(320, 560);
      tester.view.devicePixelRatio = 1;
      tester.binding.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        tester.binding.platformDispatcher.clearTextScaleFactorTestValue();
      });
      final semantics = tester.ensureSemantics();
      final flow = _Fixture(tester, reduceMotion: true);
      await flow.openHome();
      flow.narrator.onStarted!.call();
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Tutorial progress'), findsOneWidget);
      expect(find.bySemanticsLabel('Continue').hitTestable(), findsOneWidget);
      expect(find.bySemanticsLabel('Skip').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await flow.tap('Pause');
      expect(
        find.text('Narration paused. Replay restarts this step.'),
        findsOneWidget,
      );
      await flow.tap('Replay');
      expect(find.text('Preparing narration'), findsOneWidget);
      await flow.close();
      semantics.dispose();
    },
  );
}

class _Fixture {
  _Fixture(this.tester, {this.reduceMotion = false}) {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_historyChannel, (call) async {
      if (call.method == 'finishTutorial') {
        history = call.arguments as String;
        return null;
      }
      return switch (call.method) {
        'tutorialOutcome' => history,
        'consumeFirstLaunch' => false,
        _ => throw MissingPluginException(),
      };
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(_historyChannel, null),
    );
  }

  final WidgetTester tester;
  final bool reduceMotion;
  final List<String> events = [];
  late final narrator = _Narrator(events);
  late final recognizer = _Recognizer(events);
  late GuidanceController guidance;
  String? history;
  var _opened = false;

  Future<void> openHome() async {
    if (_opened) await close();
    guidance = GuidanceController(
      audio: AudioGuidanceService(engine: TestSpeech()),
    );
    _opened = true;
    await tester.pumpWidget(
      MaterialApp(
        theme: ListenVisionTheme.build(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(disableAnimations: reduceMotion),
          child: child!,
        ),
        home: HomeScreen(
          controller: guidance,
          voiceEngine: recognizer,
          tutorialStore: const TutorialStore(),
          tutorialNarratorBuilder: () => narrator,
          cameraBuilder: (_, _) =>
              throw StateError('Tutorial must leave the camera off'),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  Future<void> close() async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    guidance.dispose();
    _opened = false;
  }
}

class _Narrator implements TutorialNarrator {
  _Narrator(this.events);
  final List<String> events;
  Completer<bool>? speech, stopGate;
  VoidCallback? onStarted;
  bool startUnavailable = false;

  @override
  Future<bool> speak(String text, {required VoidCallback onStarted}) {
    events.add('speak');
    this.onStarted = onStarted;
    if (startUnavailable) return Future.value(false);
    return (speech = Completer<bool>()).future;
  }

  @override
  Future<bool> stop() async {
    events.add('speech stop');
    final gate = stopGate;
    stopGate = null;
    if (gate != null && !await gate.future) return false;
    speech?.complete(true);
    speech = null;
    return true;
  }

  @override
  void dispose() {}
}

class _Recognizer implements VoiceRecognitionEngine {
  _Recognizer(this.events);
  final List<String> events;
  Completer<String?>? pending;
  Completer<void>? cancelGate;
  int turns = 0;

  @override
  Future<String?> listen() {
    events.add('mic open');
    turns++;
    return (pending = Completer<String?>()).future;
  }

  @override
  Future<void> cancel() async {
    events.add('mic close');
    final gate = cancelGate;
    cancelGate = null;
    if (gate != null) await gate.future;
    final turn = pending;
    if (turn != null && !turn.isCompleted) turn.complete();
  }
}
