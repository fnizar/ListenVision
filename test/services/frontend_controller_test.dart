import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:listenvision/controllers/guidance_controller.dart';
import 'package:listenvision/models/audio_settings.dart';
import 'package:listenvision/models/guidance_decision.dart';
import 'package:listenvision/models/obstacle_observation.dart';
import 'package:listenvision/services/audio_guidance_service.dart';
import 'package:listenvision/services/voice_command_service.dart';
import 'audio_guidance_service_test.dart' show warning;

class TestSpeech
    implements GuidanceSpeechEngine, ConfigurableGuidanceSpeechEngine {
  final warnings = <String>[];
  final confirmations = <String>[];
  AudioSettings? settings;
  @override
  Future<void> initialize() async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> speak(String message) async {
    warnings.add(message);
  }

  @override
  Future<void> confirm(String message) async {
    confirmations.add(message);
  }

  @override
  Future<void> configure(AudioSettings value) async {
    settings = value;
  }
}

class TestRecognizer implements VoiceRecognitionEngine {
  final result = Completer<String?>();
  int cancellations = 0;
  @override
  Future<String?> listen() => result.future;
  @override
  Future<void> cancel() async {
    cancellations++;
  }
}

class InterruptedSpeech extends TestSpeech {
  bool current = true;
  @override
  Future<void> confirm(String message) async {
    current = false;
    throw StateError('Confirmation interrupted by a control action.');
  }
}

void acceptWarning(GuidanceController controller, GuidanceDecision warning) {
  controller.acceptDecision(
    warning,
    batch: ObstacleObservationBatch(
      observations: [warning.observation],
      receivedAt: DateTime.utc(2026),
      uprightImageWidth: 480,
      uprightImageHeight: 720,
    ),
  );
}

void main() {
  test(
    'interrupted confirmation is not reported as unavailable audio',
    () async {
      final speech = InterruptedSpeech();
      var failures = 0;
      final service = AudioGuidanceService(
        engine: speech,
        onUnavailable: () => failures++,
      );
      await service.announceConfirmation(
        'Guidance started',
        shouldSpeak: () => speech.current,
      );
      expect(failures, 0);
      await service.dispose();
    },
  );

  test(
    'voice service errors leave controls available without dispatching commands',
    () async {
      final recognizer = TestRecognizer();
      final commands = <VoiceCommand>[];
      final voice = VoiceCommandController(
        engine: recognizer,
        onListeningChanged: (_) async {},
        onCommand: (command) async {
          commands.add(command);
        },
      );
      final listening = voice.listen();
      await pumpEventQueue();
      recognizer.result.completeError(StateError('No speech service'));
      await listening;
      expect(voice.listening, isFalse);
      expect(voice.status, contains('manual controls'));
      expect(commands, isEmpty);
      voice.dispose();
    },
  );
  test('startup confirmation waits for microphone to finish', () async {
    final speech = TestSpeech();
    final controller = GuidanceController(
      audio: AudioGuidanceService(engine: speech),
    );
    controller.start();
    await controller.setVoiceListening(true);
    await controller.cameraReady();
    expect(speech.confirmations, isEmpty);
    await controller.setVoiceListening(false);
    await pumpEventQueue();
    expect(speech.confirmations, ['Guidance started']);
    expect(controller.hapticEnabled, isFalse);
    controller.setHapticEnabled(true);
    expect(controller.hapticEnabled, isTrue);
    await controller.stop();
    controller.dispose();
  });
  test(
    'start and stop expose truthful accessible states and release camera',
    () async {
      final speech = TestSpeech();
      final controller = GuidanceController(
        audio: AudioGuidanceService(engine: speech),
      );
      expect(controller.stateText, 'Ready');
      controller.start();
      expect(controller.cameraRequested, isTrue);
      expect(controller.stateDescription, 'Starting camera.');
      controller.cameraMounted();
      await controller.cameraReady();
      expect(controller.stateText, 'Camera active');
      expect(speech.confirmations, ['Guidance started']);
      acceptWarning(controller, warning());
      expect(controller.stateText, 'Guidance active');
      expect(controller.obstacleText, 'person');
      expect(controller.positionText, 'ahead');
      expect(controller.proximityText, 'nearby');
      expect(controller.guidanceText, 'Person ahead, nearby');
      final stopping = controller.stop();
      expect(controller.cameraRequested, isFalse);
      expect(controller.stopping, isTrue);
      controller.start(); // Cannot create a second camera while releasing.
      expect(controller.cameraRequested, isFalse);
      controller.cameraReleased();
      await stopping;
      expect(controller.stateText, 'Stopped');
      expect(controller.stopping, isFalse);
      expect(controller.obstacleText, 'None');
      expect(speech.confirmations, ['Guidance started', 'Guidance stopped']);
      controller.dispose();
    },
  );

  test(
    'quick stop before mounting and camera errors remain recoverable',
    () async {
      final controller = GuidanceController(
        audio: AudioGuidanceService(engine: TestSpeech()),
      );
      controller.start();
      await controller.stop();
      controller.start();
      controller.reportCameraError();
      expect(controller.stateText, 'Error');
      expect(controller.stateDescription, contains('camera permission'));
      await controller.stop();
      controller.start();
      expect(controller.errorMessage, isNull);
      controller.dispose();
    },
  );

  test(
    'audio preferences validate rates and mute warnings and confirmations',
    () async {
      for (final rate in [double.nan, double.infinity, 0.0, 0.9]) {
        expect(() => AudioSettings(speechRate: rate), throwsArgumentError);
      }
      final speech = TestSpeech();
      final service = AudioGuidanceService(engine: speech);
      final muted = AudioSettings(speechEnabled: false, speechRate: 0.75);
      await service.updateSettings(muted);
      service.submit(warning());
      await service.announceConfirmation('Guidance started');
      await pumpEventQueue();
      expect(speech.warnings, isEmpty);
      expect(speech.confirmations, isEmpty);
      expect(speech.settings!.speechRate, 0.75);
      await service.updateSettings(muted.copyWith(speechEnabled: true));
      service.resume();
      service.submit(warning());
      await pumpEventQueue();
      expect(speech.warnings, ['Person ahead, nearby']);
      await service.dispose();
    },
  );

  test(
    'microphone use and background state suppress audio but keep manual stop',
    () async {
      final speech = TestSpeech();
      final controller = GuidanceController(
        audio: AudioGuidanceService(engine: speech),
      );
      controller.start();
      await controller.cameraReady();
      await controller.setVoiceListening(true);
      acceptWarning(controller, warning());
      await pumpEventQueue();
      expect(speech.warnings, isEmpty);
      await controller.setVoiceListening(false);
      controller.setForeground(false);
      acceptWarning(controller, warning());
      expect(controller.decision, isNull);
      expect(controller.stateDescription, contains('background'));
      controller.setForeground(true);
      acceptWarning(controller, warning());
      await pumpEventQueue();
      expect(speech.warnings, ['Person ahead, nearby']);
      await controller.stop();
      controller.dispose();
    },
  );

  test('parses explicit voice commands and short aliases', () {
    expect(parseVoiceCommand('start guidance'), VoiceCommand.startGuidance);
    expect(parseVoiceCommand(' STOP   guidance! '), VoiceCommand.stopGuidance);
    expect(parseVoiceCommand('start'), VoiceCommand.startGuidance);
    expect(parseVoiceCommand('stop'), VoiceCommand.stopGuidance);
    expect(parseVoiceCommand('Open settings'), VoiceCommand.openSettings);
    expect(parseVoiceCommand('Repeat!'), VoiceCommand.repeat);
    for (final words in [
      '',
      'please repeat everything',
      'do not start guidance',
      'restart guidance',
    ]) {
      expect(parseVoiceCommand(words), isNull);
    }
  });

  test(
    'voice session releases audio before dispatch; late cancelled result ignored',
    () async {
      final recognizer = TestRecognizer();
      final events = <Object>[];
      final voice = VoiceCommandController(
        engine: recognizer,
        onListeningChanged: (value) async {
          events.add(value);
        },
        onCommand: (command) async {
          events.add(command);
        },
      );
      final listening = voice.listen();
      await pumpEventQueue();
      recognizer.result.complete('start guidance');
      await listening;
      expect(events, [true, false, VoiceCommand.startGuidance]);
      expect(voice.listening, isFalse);
      voice.dispose();

      final stale = TestRecognizer();
      final cancelled = VoiceCommandController(
        engine: stale,
        onListeningChanged: (_) async {},
        onCommand: (command) async {
          events.add(command);
        },
      );
      final pending = cancelled.listen();
      await pumpEventQueue();
      await cancelled.cancel();
      stale.result.complete('stop guidance');
      await pending;
      expect(events, [true, false, VoiceCommand.startGuidance]);
      expect(cancelled.listening, isFalse);
      cancelled.dispose();
    },
  );
}
