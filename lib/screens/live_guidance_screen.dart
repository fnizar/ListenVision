import 'package:flutter/material.dart';

import '../controllers/guidance_controller.dart';
import '../models/live_camera_health.dart';
import '../models/obstacle_observation.dart';
import '../theme/listenvision_theme.dart';
import '../utils/proximity_utils.dart';
import '../widgets/developer_readout.dart';
import '../widgets/obstacle_text.dart';
import '../widgets/reversing_camera_overlay.dart';

class LiveGuidanceScreen extends StatefulWidget {
  const LiveGuidanceScreen({
    super.key,
    required this.controller,
    required this.developer,
    required this.preview,
    required this.onStop,
    this.onVoice,
    this.listening = false,
  });

  final GuidanceController controller;
  final bool developer, listening;
  final Widget Function(ValueChanged<LiveCameraHealth> onHealthChanged) preview;
  final VoidCallback onStop;
  final VoidCallback? onVoice;

  @override
  State<LiveGuidanceScreen> createState() => _LiveGuidanceScreenState();
}

class _LiveGuidanceScreenState extends State<LiveGuidanceScreen> {
  LiveCameraHealth? _health;
  bool _showDetails = false;

  LiveCameraHealth get _visibleHealth =>
      _health ??
      switch (widget.controller.state) {
        GuidanceState.error => LiveCameraHealth.unavailable,
        GuidanceState.cameraActive => LiveCameraHealth.waitingForFrame,
        GuidanceState.guidanceActive => LiveCameraHealth.active,
        _ => LiveCameraHealth.starting,
      };

  void _healthChanged(LiveCameraHealth health) {
    if (mounted && _health != health) setState(() => _health = health);
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final health = _visibleHealth;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) widget.onStop();
      },
      child: Scaffold(
        bottomNavigationBar: _controls(),
        body: SafeArea(
          bottom: false,
          child: LayoutBuilder(
            builder: (_, constraints) {
              final height = constraints.maxHeight;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ColoredBox(
                    color: ListenVisionColors.navy,
                    child: _bounded(
                      height * (widget.developer ? .43 : .20),
                      widget.developer
                          ? DeveloperReadout(
                              diagnostics: controller.diagnostics,
                              health: health,
                            )
                          : CameraHealthLine(health: health),
                    ),
                  ),
                  Expanded(
                    child: ColoredBox(
                      color: Colors.black,
                      child: widget.preview(_healthChanged),
                    ),
                  ),
                  if (widget.developer && _showDetails)
                    ColoredBox(
                      color: ListenVisionColors.navy,
                      child: _bounded(
                        height * .28,
                        DeveloperDetails(
                          diagnostics: controller.diagnostics,
                          health: health,
                        ),
                      ),
                    )
                  else if (!widget.developer)
                    _bounded(
                      height * .28,
                      ListenableBuilder(
                        listenable: controller.diagnostics,
                        builder: (_, _) => _ObstacleCard(
                          health: health,
                          obstacle: health.hasCurrentView
                              ? controller.decision?.observation
                              : null,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _controls() {
    final voice = widget.onVoice;
    return ColoredBox(
      color: ListenVisionColors.navy,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(Space.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.developer) ...[
                OutlinedButton.icon(
                  onPressed: () => setState(() => _showDetails = !_showDetails),
                  icon: Icon(
                    _showDetails ? Icons.expand_more : Icons.expand_less,
                  ),
                  label: Text(
                    _showDetails ? 'Hide diagnostics' : 'Show diagnostics',
                  ),
                ),
                const SizedBox(height: Space.sm),
              ],
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: widget.onStop,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(64, 64),
                      ),
                      icon: const Icon(Icons.stop_rounded),
                      label: const Text('Stop Guidance'),
                    ),
                  ),
                  if (voice != null) ...[
                    const SizedBox(width: Space.sm),
                    SizedBox.square(
                      dimension: 64,
                      child: IconButton.outlined(
                        tooltip: widget.listening
                            ? 'Cancel voice command'
                            : 'Activate voice commands',
                        onPressed: voice,
                        icon: Icon(
                          widget.listening ? Icons.mic_off : Icons.mic_none,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bounded(double height, Widget child) => ConstrainedBox(
    constraints: BoxConstraints(maxHeight: height),
    child: SingleChildScrollView(
      primary: false,
      padding: const EdgeInsets.symmetric(
        horizontal: Space.md,
        vertical: Space.sm,
      ),
      child: child,
    ),
  );
}

class _ObstacleCard extends StatelessWidget {
  const _ObstacleCard({required this.health, required this.obstacle});
  final LiveCameraHealth health;
  final ObstacleObservation? obstacle;

  @override
  Widget build(BuildContext context) {
    final current = obstacle;
    if (current == null) {
      return Text(
        health.hasCurrentView
            ? 'No current obstacle warning.'
            : 'Waiting for current guidance.',
        style: const TextStyle(color: ListenVisionColors.secondaryText),
      );
    }
    final proximity = current.proximity;
    final category = current.category ?? current.detection.className;
    final name = category.isEmpty
        ? 'Obstacle'
        : category[0].toUpperCase() + category.substring(1);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.center_focus_strong, color: proximityColor(proximity)),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Selected obstacle',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  Text(
                    '$name ${obstacleDirection(current)}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    proximity == ProximityLevel.unknown
                        ? 'Proximity unavailable'
                        : 'Estimated proximity: ${obstacleProximity(current)}',
                  ),
                  if (current.distanceMeters != null)
                    Text(estimatedDistance(current)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
