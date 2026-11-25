import 'package:flutter/material.dart';

import '../widgets/guidance_settings.dart';
import '../widgets/product_ui.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.sections,
    required this.voiceButton,
    required this.feedback,
  });

  final GuidanceSettings sections;
  final Widget? voiceButton;
  final Widget? feedback;

  @override
  Widget build(BuildContext context) => ProductPage(
    title: 'Settings',
    actions: [?voiceButton],
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [?feedback, sections],
    ),
  );
}
