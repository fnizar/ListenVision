import 'dart:math' as math;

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
    this.voiceStatus,
  });

  final GuidanceController controller;
  final bool developer, listening;
  final Widget Function(ValueChanged<LiveCameraHealth> onHealthChanged) preview;
  final VoidCallback onStop;
  final VoidCallback? onVoice;
  final String? voiceStatus;

  @override
  State<LiveGuidanceScreen> createState() => _LiveGuidanceScreenState();
}

class _LiveGuidanceScreenState extends State<LiveGuidanceScreen> {
  LiveCameraHealth? _health;
  bool _showDetails = false;
  DeveloperSection _section = DeveloperSection.selection;
  final _detailScroll = ScrollController();

  @override
  void dispose() {
    _detailScroll.dispose();
    super.dispose();
  }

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
              return Stack(
                fit: StackFit.expand,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ColoredBox(
                        color: ListenVisionColors.navy,
                        child: _bounded(
                          height * (widget.developer ? .52 : .20),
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
                      if (!widget.developer)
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
                  ),
                  if (widget.developer && _showDetails)
                    Positioned(
                      bottom: 0,
                      left: 0,
                      right: 0,
                      height: math.min(176, height * .74),
                      child: ColoredBox(
                        color: ListenVisionColors.navy,
                        child: _details(),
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

  Widget _details() => Column(
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.md),
        child: Row(
          spacing: Space.xs,
          children: [
            for (final section in DeveloperSection.values)
              Expanded(
                child: Semantics(
                  selected: _section == section,
                  child: TextButton(
                    onPressed: () {
                      if (_section == section) return;
                      if (_detailScroll.hasClients) _detailScroll.jumpTo(0);
                      setState(() => _section = section);
                    },
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      padding: const EdgeInsets.symmetric(horizontal: Space.xs),
                      textStyle: Theme.of(context).textTheme.labelMedium,
                      foregroundColor: _section == section
                          ? ListenVisionColors.background
                          : ListenVisionColors.text,
                      backgroundColor: _section == section
                          ? ListenVisionColors.amber
                          : ListenVisionColors.surface,
                    ),
                    child: Text(section.label, textAlign: TextAlign.center),
                  ),
                ),
              ),
          ],
        ),
      ),
      Expanded(
        child: Scrollbar(
          controller: _detailScroll,
          thumbVisibility: true,
          child: SingleChildScrollView(
            controller: _detailScroll,
            padding: const EdgeInsets.fromLTRB(
              Space.md,
              Space.sm,
              Space.xl,
              Space.md,
            ),
            child: DeveloperDetails(
              diagnostics: widget.controller.diagnostics,
              health: _visibleHealth,
              section: _section,
            ),
          ),
        ),
      ),
    ],
  );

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
                _spokenBanner(_visibleHealth),
              ],
              if (widget.voiceStatus case final message?) ...[
                Semantics(
                  liveRegion: true,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 120),
                    child: SingleChildScrollView(
                      primary: false,
                      child: Text(message),
                    ),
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

  Widget _spokenBanner(LiveCameraHealth health) => ListenableBuilder(
    listenable: widget.controller.diagnostics,
    builder: (_, _) {
      final obstacle = health.hasCurrentView
          ? widget.controller.decision?.observation
          : null;
      final category = obstacle?.category ?? obstacle?.detection.className;
      if (obstacle == null || category == null || category.isEmpty) {
        return const SizedBox.shrink();
      }
      final name = category[0].toUpperCase() + category.substring(1);
      final distance = obstacle.distanceMeters;
      final text = distance == null
          ? '$name ${obstacleDirection(obstacle)}'
          : '$name ${obstacleDirection(obstacle)}, '
                '${distance.toStringAsFixed(1)} m';
      return ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.only(bottom: Space.sm),
          child: DecoratedBox(
            decoration: const BoxDecoration(
              color: ListenVisionColors.amber,
              borderRadius: ListenVisionTheme.radius,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Space.lg,
                vertical: Space.sm,
              ),
              child: Row(
                spacing: Space.md,
                children: [
                  const Icon(
                    Icons.volume_up_rounded,
                    color: ListenVisionColors.background,
                  ),
                  Expanded(
                    child: Text(
                      text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: ListenVisionColors.background,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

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
