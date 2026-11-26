import 'package:flutter/material.dart';

import '../theme/listenvision_theme.dart';
import '../widgets/product_ui.dart';

class HelpScreen extends StatelessWidget {
  const HelpScreen({
    super.key,
    required this.voiceButton,
    required this.onReplayTutorial,
    this.voiceStatus,
  });

  final Widget? voiceButton;
  final Widget? voiceStatus;
  final VoidCallback onReplayTutorial;

  @override
  Widget build(BuildContext context) => ProductPage(
    title: 'Help',
    actions: [?voiceButton],
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?voiceStatus,
        const ProductSection(
          title: 'Voice commands',
          child: Padding(
            padding: EdgeInsets.all(Space.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Select Activate voice commands. When the app shows Listening, say one command. Use Cancel voice command to exit.',
                ),
                SizedBox(height: Space.lg),
                _Command('Start guidance', '“Start” also works.'),
                _Command('Stop guidance', '“Stop” also works.'),
                _Command(
                  'Open settings',
                  'Ends active guidance before opening Settings.',
                ),
                _Command(
                  'Repeat',
                  'Repeats the latest approved warning, if available.',
                ),
              ],
            ),
          ),
        ),
        Card(
          child: ProductNavigationRow(
            icon: Icons.replay_rounded,
            title: 'Replay tutorial',
            onTap: onReplayTutorial,
          ),
        ),
        const SizedBox(height: Space.lg),
        const ProductSection(
          title: 'Start and stop guidance',
          child: _HelpText([
            'On Home, select Start Guidance. Allow camera access if Android asks.',
            'Hold the phone upright with the rear camera facing the direction you are walking. Keep the lens uncovered.',
            'Select Stop Guidance to end the session and release the camera.',
          ]),
        ),
        const ProductSection(
          title: 'Speech and TalkBack',
          child: _HelpText([
            'In ListenVision Settings, select Choose Android voice to open your phone’s text-to-speech settings. Use Preview speech and Speech rate to check how warnings sound.',
            'Turn on TalkBack in Android Settings under Accessibility. Swipe to move between items, then double-tap to activate the focused item. The microphone button is available with TalkBack.',
          ]),
        ),
        const ProductSection(
          title: 'Use with a mobility aid',
          child: _HelpText([
            'ListenVision is a supplementary obstacle-awareness aid. It does not replace a cane, guide dog, or other established mobility aid.',
            'The camera can miss obstacles, especially in low light or when objects are outside its view. Keep using your mobility aid even when ListenVision is silent. ListenVision cannot determine a safe walking route.',
          ]),
        ),
        const ProductSection(
          title: 'About ListenVision',
          child: _HelpText([
            'Developed as a Computer Science capstone at Sunway University.',
          ]),
        ),
      ],
    ),
  );
}

class _HelpText extends StatelessWidget {
  const _HelpText(this.paragraphs);

  final List<String> paragraphs;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(Space.lg),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.md,
      children: [for (final paragraph in paragraphs) Text(paragraph)],
    ),
  );
}

class _Command extends StatelessWidget {
  const _Command(this.name, this.description);

  final String name;
  final String description;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Space.md),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(name, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: Space.xs),
        Text(description),
      ],
    ),
  );
}
