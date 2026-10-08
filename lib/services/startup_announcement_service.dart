import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Local Android first-opening history; each service instance claims it once.
class StartupAnnouncementService {
  static const firstLaunchMessage =
      'Welcome to ListenVision. Double tap anywhere to activate voice commands, or select Start Guidance.';
  static const returningMessage =
      'ListenVision ready. Double tap anywhere to activate voice commands.';
  static const _channel = MethodChannel('listenvision/accessibility');
  Future<String>? _message;

  /// Existing control confirmations have a five-second completion limit. Keep
  /// the welcome wording intact, but use short phrases that also fit slow speech.
  static List<String> phrases(String message) => message == firstLaunchMessage
      ? const [
          'Welcome to ListenVision.',
          'Double tap anywhere',
          'to activate voice commands,',
          'or select Start Guidance.',
        ]
      : const [
          'ListenVision ready.',
          'Double tap anywhere',
          'to activate voice commands.',
        ];

  Future<String> messageForOpening() => _message ??= _loadMessage();

  Future<String> _loadMessage() async {
    try {
      final first = await _channel.invokeMethod<bool>('consumeFirstLaunch');
      return first == true ? firstLaunchMessage : returningMessage;
    } on PlatformException {
      if (kDebugMode) {
        debugPrint('Welcome history unavailable; using ready message.');
      }
    } on MissingPluginException {
      // Non-Android hosts can still announce readiness without claiming history.
      if (kDebugMode) {
        debugPrint('Welcome history is available on Android only.');
      }
    }
    return returningMessage;
  }
}
