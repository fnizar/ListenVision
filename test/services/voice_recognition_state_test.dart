import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:listenvision/controllers/guidance_controller.dart';
import 'package:listenvision/services/audio_guidance_service.dart';
import 'package:listenvision/services/voice_command_service.dart';
import 'frontend_controller_test.dart' show TestRecognizer, TestSpeech;

class RecoveringRecognizer implements VoiceRecognitionEngine {
  int attempts = 0;
  @override
  Future<String?> listen() async {
    if (++attempts == 1) throw PlatformException(code: 'server_error');
    return 'Repeat';
  }

  @override
  Future<void> cancel() async {}
}

void main() {
  test(
    'activation prompt finishes before capture and cancellation prevents capture',
    () async {
      final prompt = Completer<void>();
      final recognizer = TestRecognizer();
      final changes = <bool>[];
      final voice = VoiceCommandController(
        engine: recognizer,
        onListeningChanged: (value) async => changes.add(value),
        onCommand: (_) async {},
      );
      final request = voice.listen(beforeListening: () => prompt.future);
      await pumpEventQueue();
      expect(voice.listening, isTrue);
      expect(changes, isEmpty);
      await voice.cancel();
      prompt.complete();
      await request;
      expect(changes, [false]);
      expect(voice.listening, isFalse);
      voice.dispose();
    },
  );

  test(
    'service failure is not retried until a new explicit activation',
    () async {
      final recognizer = RecoveringRecognizer();
      final commands = <VoiceCommand>[];
      final voice = VoiceCommandController(
        engine: recognizer,
        onListeningChanged: (_) async {},
        onCommand: (value) async => commands.add(value),
      );
      await voice.listen();
      expect(recognizer.attempts, 1);
      expect(voice.listening, isFalse);
      expect(commands, isEmpty);
      await voice.listen();
      expect(recognizer.attempts, 2);
      expect(commands, [VoiceCommand.repeat]);
      voice.dispose();
    },
  );
  for (final code in [
    'unavailable',
    'client_error',
    'busy',
    'no_match',
    'timeout',
    'microphone_denied',
    'server_error',
    'network_error',
  ]) {
    test(
      '$code releases microphone before accessible failure feedback',
      () async {
        final recognizer = TestRecognizer();
        final events = <String>[];
        final voice = VoiceCommandController(
          engine: recognizer,
          onListeningChanged: (value) async => events.add('listening:$value'),
          onCommand: (_) async => events.add('command'),
          onFailure: (message) async => events.add(message),
        );
        final request = voice.listen();
        await pumpEventQueue();
        recognizer.result.completeError(
          PlatformException(code: code, message: 'Please use manual controls.'),
        );
        await request;
        expect(voice.listening, isFalse);
        expect(events, [
          'listening:true',
          'listening:false',
          'Please use manual controls.',
        ]);
        voice.dispose();
      },
    );
  }

  test('overlapping taps do not create another recognition session', () async {
    final recognizer = TestRecognizer();
    var starts = 0;
    final commands = <VoiceCommand>[];
    final voice = VoiceCommandController(
      engine: recognizer,
      onListeningChanged: (value) async {
        if (value) starts++;
      },
      onCommand: (value) async => commands.add(value),
    );
    final first = voice.listen();
    await pumpEventQueue();
    await voice.listen();
    recognizer.result.complete('Start');
    await first;
    expect(starts, 1);
    expect(commands, [VoiceCommand.startGuidance]);
    voice.dispose();
  });

  test('cancelled error cannot announce stale feedback', () async {
    final recognizer = TestRecognizer();
    final feedback = <String>[];
    final voice = VoiceCommandController(
      engine: recognizer,
      onListeningChanged: (_) async {},
      onCommand: (_) async {},
      onFailure: (message) async => feedback.add(message),
    );
    final request = voice.listen();
    await pumpEventQueue();
    await voice.cancel();
    recognizer.result.completeError(PlatformException(code: 'unavailable'));
    await request;
    expect(feedback, isEmpty);
    expect(voice.status, 'Voice listening cancelled.');
    expect(voice.listening, isFalse);
    voice.dispose();
  });

  test('voice failure confirmation works while guidance is active', () async {
    final speech = TestSpeech();
    final guidance = GuidanceController(
      audio: AudioGuidanceService(engine: speech),
    );
    guidance.start();
    await guidance.cameraReady();
    await guidance.setVoiceListening(true);
    await guidance.announceVoiceFeedback('Unavailable');
    expect(speech.confirmations, ['Guidance started']);
    await guidance.setVoiceListening(false);
    await guidance.announceVoiceFeedback('Unavailable');
    expect(speech.confirmations, ['Guidance started', 'Unavailable']);
    await guidance.stop();
    guidance.dispose();
  });
}
