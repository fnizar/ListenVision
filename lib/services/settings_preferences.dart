import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/audio_settings.dart';

class SettingsPreferences {
  const SettingsPreferences({
    required this.audio,
    required this.voiceEnabled,
    required this.hapticsEnabled,
    required this.largeText,
  });

  final AudioSettings audio;
  final bool voiceEnabled;
  final bool hapticsEnabled;
  final bool largeText;
}

class SettingsStore {
  const SettingsStore();

  static const _channel = MethodChannel('listenvision/preferences');

  static SettingsStore? get forPlatform =>
      !kIsWeb && Platform.isAndroid ? const SettingsStore() : null;

  Future<SettingsPreferences?> load() async {
    final values = await _channel.invokeMapMethod<String, Object?>('load');
    if (values == null) return null;
    final rate = values['speechRate'];
    return SettingsPreferences(
      audio: AudioSettings(
        speechEnabled: values['speechEnabled'] != false,
        speechRate: rate is num && rate.isFinite && rate >= 0.25 && rate <= 0.75
            ? rate.toDouble()
            : 0.5,
      ),
      voiceEnabled: values['voiceEnabled'] != false,
      hapticsEnabled: values['hapticsEnabled'] == true,
      largeText: values['largeText'] == true,
    );
  }

  Future<void> save(SettingsPreferences preferences) =>
      _channel.invokeMethod<void>('save', {
        'speechEnabled': preferences.audio.speechEnabled,
        'speechRate': preferences.audio.speechRate,
        'voiceEnabled': preferences.voiceEnabled,
        'hapticsEnabled': preferences.hapticsEnabled,
        'largeText': preferences.largeText,
      });
}
