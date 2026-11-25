import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Local Android first-opening history; each service instance claims it once.
class StartupAnnouncementService {
  static const firstLaunchMessage =
      'Welcome to ListenVision. Select Start Guidance or Activate voice commands.';
  static const returningMessage =
      'ListenVision ready. Select Start Guidance or Activate voice commands.';
  static const _channel = MethodChannel('listenvision/accessibility');
  Future<String>? _message;

  /// Keep each confirmation short enough to complete at slower speech rates.
  static List<String> phrases(String message, {bool voiceEnabled = true}) => [
    message == firstLaunchMessage
        ? 'Welcome to ListenVision.'
        : 'ListenVision ready.',
    if (voiceEnabled) ...[
      'Select Start Guidance',
      'or Activate voice commands.',
    ] else
      'Select Start Guidance.',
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
      if (kDebugMode) {
        debugPrint('Welcome history is available on Android only.');
      }
    }
    return returningMessage;
  }
}
