import 'package:flutter/material.dart';
import '../controllers/guidance_controller.dart';

/// Setup presentation delegates audio and haptic preferences to the controller.
class GuidanceSettings extends StatelessWidget {
  final GuidanceController controller;
  final bool voiceEnabled, largeText, developerMode;
  final ValueChanged<bool> onVoiceChanged,
      onLargeTextChanged,
      onDeveloperChanged;
  final Future<void> Function(String) announce;
  const GuidanceSettings({
    super.key,
    required this.controller,
    required this.voiceEnabled,
    required this.largeText,
    required this.developerMode,
    required this.onVoiceChanged,
    required this.onLargeTextChanged,
    required this.onDeveloperChanged,
    required this.announce,
  });

  static String rateName(double rate) => rate < 0.5
      ? 'slow'
      : rate > 0.5
      ? 'fast'
      : 'normal';

  @override
  Widget build(BuildContext context) => Column(
    children: [
      ExpansionTile(
        title: const Text('Audio & Speech'),
        children: [
          SwitchListTile(
            title: const Text('Speech enabled'),
            value: controller.audioSettings.speechEnabled,
            onChanged: (enabled) async {
              await controller.updateAudioSettings(
                controller.audioSettings.copyWith(speechEnabled: enabled),
              );
              await announce('Speech ${enabled ? 'enabled' : 'disabled'}');
            },
          ),
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Use Android media volume buttons for warning volume. Choose a voice in Android text-to-speech settings.',
            ),
          ),
        ],
      ),
      ExpansionTile(
        title: const Text('Speech rate'),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                Text(
                  'Speech rate: ${rateName(controller.audioSettings.speechRate)}',
                ),
                Slider(
                  min: 0.25,
                  max: 0.75,
                  divisions: 4,
                  value: controller.audioSettings.speechRate,
                  label: rateName(controller.audioSettings.speechRate),
                  semanticFormatterCallback: (rate) =>
                      'Speech rate ${rateName(rate)}',
                  onChanged: (rate) {
                    controller.updateAudioSettings(
                      controller.audioSettings.copyWith(speechRate: rate),
                    );
                  },
                  onChangeEnd: (rate) {
                    announce('Speech rate ${rateName(rate)}');
                  },
                ),
              ],
            ),
          ),
        ],
      ),
      ExpansionTile(
        title: const Text('Voice commands'),
        children: [
          SwitchListTile(
            title: const Text('Voice commands enabled'),
            value: voiceEnabled,
            onChanged: onVoiceChanged,
          ),
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Activate the microphone, then say “Start guidance” or “Stop guidance”. Android speech services are required; offline support depends on the device.',
            ),
          ),
        ],
      ),
      ExpansionTile(
        title: const Text('Haptic feedback'),
        children: [
          SwitchListTile(
            title: const Text('Haptic warnings enabled'),
            subtitle: const Text('Brief vibration for very close obstacles'),
            value: controller.hapticEnabled,
            onChanged: (enabled) {
              controller.setHapticEnabled(enabled);
              announce('Haptic warnings ${enabled ? 'enabled' : 'disabled'}');
            },
          ),
        ],
      ),
      ExpansionTile(
        title: const Text('Accessibility settings'),
        children: [
          SwitchListTile(
            title: const Text('Larger text'),
            value: largeText,
            onChanged: onLargeTextChanged,
          ),
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'High contrast and screen-reader labels are always enabled. Enable TalkBack in Android accessibility settings. System text size is respected.',
            ),
          ),
        ],
      ),
      ExpansionTile(
        title: const Text('Help / tutorial'),
        children: const [
          Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Press Start Guidance and hold the rear camera facing your walking direction. Listen for concise warnings. Press Stop Guidance to return to setup. The camera does not detect every hazard; use your usual mobility aid. Distance estimates are approximate.',
            ),
          ),
        ],
      ),
      ExpansionTile(
        title: const Text('Developer tools'),
        children: [
          SwitchListTile(
            title: const Text('Developer mode'),
            subtitle: const Text('Show camera diagnostics for testing'),
            value: developerMode,
            onChanged: onDeveloperChanged,
          ),
        ],
      ),
    ],
  );
}
