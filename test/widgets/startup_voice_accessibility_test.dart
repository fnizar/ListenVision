import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:listenvision/controllers/guidance_controller.dart';
import 'package:listenvision/screens/home_screen.dart';
import 'package:listenvision/services/audio_guidance_service.dart';
import 'package:listenvision/services/startup_announcement_service.dart';
import 'package:listenvision/services/voice_command_service.dart';
import '../services/frontend_controller_test.dart'
    show TestSpeech, TestRecognizer;

void main() {
  const channel = MethodChannel('listenvision/accessibility');
  var opened = false;
  var claims = 0;
  setUp(() {
    opened = false;
    claims = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          expect(call.method, 'consumeFirstLaunch');
          claims++;
          final first = !opened;
          opened = true;
          return first;
        });
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null),
  );

  testWidgets('welcome once after frame; rebuild and resume do not repeat it', (
    tester,
  ) async {
    final speech = TestSpeech();
    final guidance = GuidanceController(
      audio: AudioGuidanceService(engine: speech),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(controller: guidance, voiceEngine: TestRecognizer()),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      speech.confirmations.join(' '),
      StartupAnnouncementService.firstLaunchMessage,
    );
    await guidance.updateAudioSettings(guidance.audioSettings);
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(
      speech.confirmations.join(' '),
      StartupAnnouncementService.firstLaunchMessage,
    );
    expect(claims, 1);
    await tester.pumpWidget(const SizedBox());
    guidance.dispose();
  });

  testWidgets('background opening defers welcome until resumed', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    final speech = TestSpeech();
    final guidance = GuidanceController(
      audio: AudioGuidanceService(engine: speech),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(controller: guidance, voiceEngine: TestRecognizer()),
      ),
    );
    await tester.pumpAndSettle();
    expect(speech.confirmations, isEmpty);
    expect(claims, 0);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(
      speech.confirmations.join(' '),
      StartupAnnouncementService.firstLaunchMessage,
    );
    expect(claims, 1);
    await tester.pumpWidget(const SizedBox());
    guidance.dispose();
  });

  testWidgets('a new opening uses persistent returning message', (
    tester,
  ) async {
    for (final expected in [
      StartupAnnouncementService.firstLaunchMessage,
      StartupAnnouncementService.returningMessage,
    ]) {
      final speech = TestSpeech();
      final guidance = GuidanceController(
        audio: AudioGuidanceService(engine: speech),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(controller: guidance, voiceEngine: TestRecognizer()),
        ),
      );
      await tester.pumpAndSettle();
      expect(speech.confirmations.join(' '), expected);
      await tester.pumpWidget(const SizedBox());
      guidance.dispose();
    }
    expect(claims, 2);
  });

  testWidgets('double tap activates one voice session after spoken prompt', (
    tester,
  ) async {
    final speech = TestSpeech();
    final recognizer = TestRecognizer();
    final guidance = GuidanceController(
      audio: AudioGuidanceService(engine: speech),
    );
    var listeningChanges = 0;
    final voice = VoiceCommandController(
      engine: recognizer,
      onListeningChanged: (value) async {
        if (value) {
          listeningChanges++;
          expect(
            speech.confirmations.last,
            'Voice commands activated. Listening.',
          );
        }
        await guidance.setVoiceListening(value);
      },
      onCommand: guidance.handleCommand,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          controller: guidance,
          voiceController: voice,
          cameraBuilder: (_, debug) => const ColoredBox(color: Colors.black),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final point = tester.getCenter(find.text('ListenVision'));
    final first = await tester.createGesture();
    await first.down(point, timeStamp: const Duration(milliseconds: 10));
    await first.up(timeStamp: const Duration(milliseconds: 30));
    await tester.pump(const Duration(milliseconds: 100));
    final second = await tester.createGesture();
    await second.down(point, timeStamp: const Duration(milliseconds: 130));
    await second.up(timeStamp: const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
    expect(voice.listening, isTrue);
    expect(listeningChanges, 1);
    expect(guidance.cameraRequested, isFalse);
    final third = await tester.createGesture();
    await third.down(point, timeStamp: const Duration(milliseconds: 300));
    await third.up(timeStamp: const Duration(milliseconds: 320));
    await tester.pump(const Duration(milliseconds: 100));
    final fourth = await tester.createGesture();
    await fourth.down(point, timeStamp: const Duration(milliseconds: 420));
    await fourth.up(timeStamp: const Duration(milliseconds: 440));
    await tester.pumpAndSettle();
    expect(listeningChanges, 1);
    recognizer.result.complete('Start guidance');
    await tester.pumpAndSettle();
    // The fake camera keeps this interaction test independent of hardware.
    await guidance.stop();
    await tester.pumpWidget(const SizedBox());
    voice.dispose();
    guidance.dispose();
  });

  testWidgets('dispose while welcome history loads prevents speech', (
    tester,
  ) async {
    final pending = Completer<bool>();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (_) => pending.future,
    );
    final speech = TestSpeech();
    final guidance = GuidanceController(
      audio: AudioGuidanceService(engine: speech),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(controller: guidance, voiceEngine: TestRecognizer()),
      ),
    );
    await tester.pumpWidget(const SizedBox());
    pending.complete(true);
    await tester.pumpAndSettle();
    expect(speech.confirmations, isEmpty);
    guidance.dispose();
  });
}
