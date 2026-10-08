import 'package:flutter_test/flutter_test.dart';
import 'package:listenvision/controllers/guidance_controller.dart';
import 'package:listenvision/services/audio_guidance_service.dart';
import 'package:listenvision/services/voice_command_service.dart';
import 'frontend_controller_test.dart' show TestSpeech, acceptWarning;
import 'audio_guidance_service_test.dart' show warning;

void main() {
  test('voice start confirms starting; stop closes guidance', () async {
    final speech = TestSpeech();
    final controller = GuidanceController(
      audio: AudioGuidanceService(engine: speech),
    );
    await controller.handleCommand(VoiceCommand.startGuidance);
    expect(controller.cameraRequested, isTrue);
    await controller.cameraReady();
    expect(speech.confirmations, contains('Starting guidance.'));
    await controller.handleCommand(VoiceCommand.stopGuidance);
    expect(controller.cameraRequested, isFalse);
    controller.dispose();
  });
  test('repeat uses latest approved wording and handles no warning', () async {
    final speech = TestSpeech();
    final controller = GuidanceController(
      audio: AudioGuidanceService(engine: speech),
    );
    await controller.handleCommand(VoiceCommand.repeat);
    expect(speech.confirmations, contains('No guidance message to repeat.'));
    controller.start();
    await controller.cameraReady();
    acceptWarning(controller, warning());
    await pumpEventQueue();
    await controller.handleCommand(VoiceCommand.repeat);
    expect(speech.confirmations.last, 'Person ahead, nearby');
    await controller.handleCommand(VoiceCommand.openSettings);
    expect(controller.cameraRequested, isFalse);
    expect(speech.confirmations.last, 'Settings opened.');
    await controller.handleCommand(VoiceCommand.repeat);
    expect(speech.confirmations.last, 'No guidance message to repeat.');
    controller.dispose();
  });
}
