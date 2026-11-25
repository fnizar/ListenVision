import 'package:flutter/material.dart';

import '../models/audio_settings.dart';
import '../theme/listenvision_theme.dart';
import 'product_ui.dart';

class GuidanceSettings extends StatelessWidget {
  const GuidanceSettings({
    super.key,
    required this.audio,
    required this.voiceEnabled,
    required this.hapticsEnabled,
    required this.largeText,
    required this.developerMode,
    required this.openVoiceSelection,
    required this.previewSpeech,
    required this.onSpeechRateChanged,
    required this.onSpeechRateCommitted,
    required this.onVoiceChanged,
    required this.onSpeechChanged,
    required this.onHapticsChanged,
    required this.onLargeTextChanged,
    required this.onDeveloperChanged,
    required this.openHelp,
  });

  final AudioSettings audio;
  final bool voiceEnabled, hapticsEnabled, largeText, developerMode;
  final VoidCallback openVoiceSelection, openHelp;
  final VoidCallback? previewSpeech;
  final ValueChanged<double> onSpeechRateChanged, onSpeechRateCommitted;
  final ValueChanged<bool> onVoiceChanged,
      onSpeechChanged,
      onHapticsChanged,
      onLargeTextChanged,
      onDeveloperChanged;

  static String rateLabel(double rate) {
    final percent = (rate * 200).round();
    if (percent == 100) return 'Normal';
    return '$percent% of normal';
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ProductSection(
        title: 'Speech and voice',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ProductNavigationRow(
              icon: Icons.record_voice_over_outlined,
              title: 'Choose Android voice',
              subtitle: 'Opens Android text-to-speech settings',
              onTap: openVoiceSelection,
            ),
            const Divider(height: 1, indent: Space.lg, endIndent: Space.lg),
            ListTile(
              minTileHeight: 64,
              leading: const Icon(Icons.play_circle_outline_rounded),
              title: const Text('Preview speech'),
              subtitle: Text(
                audio.speechEnabled
                    ? 'Hear a sample at the current speed'
                    : 'Turn on audio guidance to hear a sample',
              ),
              enabled: previewSpeech != null,
              onTap: previewSpeech,
            ),
          ],
        ),
      ),
      ProductSection(
        title: 'Speech rate',
        child: Padding(
          padding: const EdgeInsets.all(Space.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                rateLabel(audio.speechRate),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Semantics(
                label: 'Speech rate',
                child: Slider(
                  value: audio.speechRate,
                  min: 0.25,
                  max: 0.75,
                  divisions: 10,
                  semanticFormatterCallback: rateLabel,
                  onChanged: onSpeechRateChanged,
                  onChangeEnd: onSpeechRateCommitted,
                ),
              ),
            ],
          ),
        ),
      ),
      ProductSection(
        title: 'Voice commands',
        child: SwitchListTile(
          title: const Text('Voice commands enabled'),
          subtitle: const Text('Use the microphone button to give a command.'),
          value: voiceEnabled,
          onChanged: onVoiceChanged,
        ),
      ),
      ProductSection(
        title: 'Audio guidance',
        child: SwitchListTile(
          title: const Text('Speech enabled'),
          subtitle: const Text(
            'Speak warnings and confirmations. Adjust volume with Android media controls.',
          ),
          value: audio.speechEnabled,
          onChanged: onSpeechChanged,
        ),
      ),
      ProductSection(
        title: 'Haptic feedback',
        child: SwitchListTile(
          title: const Text('Haptic warnings enabled'),
          subtitle: const Text('Vibrate for a selected very close obstacle.'),
          value: hapticsEnabled,
          onChanged: onHapticsChanged,
        ),
      ),
      ProductSection(
        title: 'Accessibility',
        child: SwitchListTile(
          title: const Text('Larger text'),
          subtitle: const Text('Increase the app’s minimum text size.'),
          value: largeText,
          onChanged: onLargeTextChanged,
        ),
      ),
      ProductSection(
        title: 'Developer mode',
        child: SwitchListTile(
          title: const Text('Show camera diagnostics'),
          subtitle: const Text(
            'For testing. Resets when ListenVision restarts.',
          ),
          value: developerMode,
          onChanged: onDeveloperChanged,
        ),
      ),
      ProductSection(
        title: 'Help and About',
        child: ProductNavigationRow(
          icon: Icons.help_outline_rounded,
          title: 'Help and commands',
          onTap: openHelp,
        ),
      ),
    ],
  );
}
