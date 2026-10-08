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
  final Future<void> Function() openVoiceSelection;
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
    required this.openVoiceSelection,
  });

  static String rateName(double rate) => rate < 0.5
      ? 'slow'
      : rate > 0.5
      ? 'fast'
      : 'normal';

  @override
  Widget build(BuildContext context) => Column(
    children:
        [
              ExpansionTile(
                minTileHeight: 72,
                leading: const Icon(Icons.volume_up_outlined),
                title: const Text('Audio & Speech'),
                children: [
                  SwitchListTile(
                    title: const Text('Speech enabled'),
                    value: controller.audioSettings.speechEnabled,
                    onChanged: (enabled) async {
                      await controller.updateAudioSettings(
                        controller.audioSettings.copyWith(
                          speechEnabled: enabled,
                        ),
                      );
                      await announce(
                        'Speech ${enabled ? 'enabled' : 'disabled'}.',
                      );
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
                minTileHeight: 72,
                leading: const Icon(Icons.speed),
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
                              controller.audioSettings.copyWith(
                                speechRate: rate,
                              ),
                            );
                          },
                          onChangeEnd: (rate) {
                            announce('Speech rate set to ${rateName(rate)}.');
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              ExpansionTile(
                minTileHeight: 72,
                leading: const Icon(Icons.record_voice_over_outlined),
                title: const Text('Voice selection'),
                children: [
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'Select your preferred English voice in Android text-to-speech settings. Available voices depend on your installed speech engine.',
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: OutlinedButton(
                      onPressed: openVoiceSelection,
                      child: const Text('Choose Android voice'),
                    ),
                  ),
                ],
              ),
              ExpansionTile(
                minTileHeight: 72,
                leading: const Icon(Icons.mic_none),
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
                      'Activate the microphone, then say “Start”, “Stop”, “Open settings”, or “Repeat”. An Android English speech service is required. On-device recognition is preferred; the standard fallback may use a network. Recognition is not continuous.',
                    ),
                  ),
                ],
              ),
              ExpansionTile(
                minTileHeight: 72,
                leading: const Icon(Icons.vibration),
                title: const Text('Haptic feedback'),
                children: [
                  SwitchListTile(
                    title: const Text('Haptic warnings enabled'),
                    subtitle: const Text(
                      'Brief vibration for very close obstacles',
                    ),
                    value: controller.hapticEnabled,
                    onChanged: (enabled) {
                      controller.setHapticEnabled(enabled);
                      announce(
                        'Haptic feedback ${enabled ? 'enabled' : 'disabled'}.',
                      );
                    },
                  ),
                ],
              ),
              ExpansionTile(
                minTileHeight: 72,
                leading: const Icon(Icons.accessibility_new),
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
                minTileHeight: 72,
                leading: const Icon(Icons.help_outline),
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
            ]
            .map(
              (tile) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Card(
                  margin: EdgeInsets.zero,
                  color: const Color(0xFF152034),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: const BorderSide(color: Color(0xFF334761)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: tile,
                ),
              ),
            )
            .toList(),
  );
}
