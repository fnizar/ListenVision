import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

enum VoiceCommand { startGuidance, stopGuidance, openSettings, repeat }

/// Accept only explicit commands; unrelated conversation must not start a camera.
VoiceCommand? parseVoiceCommand(String words) {
  final command = words
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z\s]'), '')
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ');
  return switch (command) {
    'start' || 'start guidance' => VoiceCommand.startGuidance,
    'stop' || 'stop guidance' => VoiceCommand.stopGuidance,
    'open settings' => VoiceCommand.openSettings,
    'repeat' => VoiceCommand.repeat,
    _ => null,
  };
}

abstract class VoiceRecognitionEngine {
  Future<String?> listen();
  Future<void> cancel();
}

/// Prefers Android on-device recognition; the system fallback may use a network.
/// No remote API integration or continuous listening.
class AndroidVoiceRecognitionEngine implements VoiceRecognitionEngine {
  static const _channel = MethodChannel('listenvision/voice_commands');
  static Future<void> openVoiceSettings() =>
      _channel.invokeMethod<void>('openVoiceSettings');
  int _generation = 0;
  @override
  Future<String?> listen() async {
    final generation = ++_generation;
    final granted = await Permission.microphone.request().isGranted;
    if (generation != _generation) return null;
    if (!granted) {
      throw PlatformException(
        code: 'microphone_denied',
        message:
            'Microphone permission is needed for voice commands. Manual controls remain available.',
      );
    }
    return _channel.invokeMethod<String>('listen');
  }

  @override
  Future<void> cancel() {
    ++_generation;
    return _channel.invokeMethod<void>('cancel');
  }
}

/// One microphone-triggered session. Recognition is finished before dispatching
/// a command, so spoken confirmations cannot be captured as new commands.
class VoiceCommandController extends ChangeNotifier {
  final VoiceRecognitionEngine _engine;
  final Future<void> Function(bool listening) onListeningChanged;
  final Future<void> Function(VoiceCommand command) onCommand;
  final Future<void> Function(String message)? onFailure;
  bool listening = false;
  static const activationHint =
      'Tap the microphone, then say Start, Stop, Open settings, or Repeat.';
  String status = activationHint;
  int _generation = 0;
  bool _closed = false;

  VoiceCommandController({
    VoiceRecognitionEngine? engine,
    required this.onListeningChanged,
    required this.onCommand,
    this.onFailure,
  }) : _engine = engine ?? AndroidVoiceRecognitionEngine();

  Future<void> listen({Future<void> Function()? beforeListening}) async {
    if (listening || _closed) return;
    final generation = ++_generation;
    listening = true;
    status = 'Listening for Start, Stop, Open settings, or Repeat.';
    notifyListeners();
    VoiceCommand? command;
    String? failure;
    try {
      // Reserve the session immediately, but speak the activation prompt before
      // pausing speech/opening the microphone. Cancellation invalidates both.
      await beforeListening?.call();
      if (_closed || generation != _generation) return;
      await onListeningChanged(true);
      if (_closed || generation != _generation) return;
      final words = await _engine.listen();
      if (_closed || generation != _generation) return;
      command = words == null ? null : parseVoiceCommand(words);
      status = command == null
          ? 'No recognised command. Try again or use the Start or Stop button.'
          : 'Command recognised: ${switch (command) {
              VoiceCommand.startGuidance => 'Start guidance',
              VoiceCommand.stopGuidance => 'Stop guidance',
              VoiceCommand.openSettings => 'Open settings',
              VoiceCommand.repeat => 'Repeat',
            }}.';
    } on PlatformException catch (error) {
      if (_closed || generation != _generation) return;
      status =
          error.message ??
          'Voice commands are unavailable on this device. Please use manual controls.';
      failure = status;
    } catch (_) {
      if (_closed || generation != _generation) return;
      status =
          'Voice commands are unavailable on this device. Please use manual controls.';
      failure = status;
    } finally {
      if (!_closed && generation == _generation) {
        listening = false;
        await onListeningChanged(false);
        if (!_closed) notifyListeners();
      }
    }
    // Speak only after the microphone is released; cancellation invalidates it.
    if (!_closed && generation == _generation && failure != null) {
      await onFailure?.call(failure);
    }
    if (!_closed && generation == _generation && command != null) {
      await onCommand(command);
    }
  }

  Future<void> cancel() async {
    ++_generation;
    if (!listening) return;
    listening = false;
    try {
      await _engine.cancel();
    } catch (_) {
      /* Manual controls still work. */
    }
    await onListeningChanged(false);
    if (!_closed) {
      status = 'Voice listening cancelled.';
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _closed = true;
    ++_generation;
    _engine.cancel().catchError((Object _) {});
    super.dispose();
  }
}
