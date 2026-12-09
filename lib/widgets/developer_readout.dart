import 'package:flutter/material.dart';

import '../models/live_camera_health.dart';
import '../models/obstacle_observation.dart';
import '../services/guidance_diagnostics.dart';
import '../theme/listenvision_theme.dart';
import 'obstacle_text.dart';
import 'product_ui.dart';

String _ms(int? us) =>
    us == null ? 'Unavailable' : '${(us / 1000).toStringAsFixed(0)} ms';

enum DeveloperSection {
  selection('Selection'),
  audio('Audio'),
  frames('Frames');

  const DeveloperSection(this.label);
  final String label;
}

class DeveloperReadout extends StatelessWidget {
  const DeveloperReadout({
    super.key,
    required this.diagnostics,
    required this.health,
  });

  final GuidanceDiagnostics diagnostics;
  final LiveCameraHealth health;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: diagnostics,
    builder: (context, _) {
      final frame = health.hasCurrentView ? diagnostics.latestFrame : null;
      final fps = frame == null ? null : diagnostics.framesPerSecond;
      final drop = frame == null || diagnostics.receivedFrames == 0
          ? null
          : 100 * diagnostics.droppedFrames / diagnostics.receivedFrames;
      final detector = switch (diagnostics.modelId) {
        'yolov8n-coco' => 'YOLOv8n · COCO',
        'yoloe-11s-listenvision-320' => 'YOLOE-11s · 320',
        'unknown' => 'Detector pending',
        final id => id,
      };
      final executor = switch (diagnostics.executor) {
        'nnapi' => 'NNAPI requested',
        'cpu' => 'CPU fallback',
        'unknown' => 'Executor unavailable',
        final value => value,
      };
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _BrandHeader(),
          const SizedBox(height: Space.xs),
          _MetricRow(
            ('Processed FPS', fps?.toStringAsFixed(1) ?? 'Unavailable'),
            ('Inference', _ms(frame?.inferenceCallUs)),
          ),
          const SizedBox(height: Space.xs),
          _MetricRow(
            (
              'Dropped frames',
              drop == null ? 'Unavailable' : '${drop.round()}%',
            ),
            ('Total latency', _ms(frame?.totalUs)),
          ),
          const SizedBox(height: Space.sm),
          CameraHealthLine(health: health, compact: true),
          const SizedBox(height: Space.xs),
          Text(
            '$detector  •  $executor',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (frame == null)
            Text(
              'Waiting for current readings',
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      );
    },
  );
}

class CameraHealthLine extends StatelessWidget {
  const CameraHealthLine({
    super.key,
    required this.health,
    this.compact = false,
  });
  final LiveCameraHealth health;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final alert = switch (health) {
      LiveCameraHealth.interrupted ||
      LiveCameraHealth.unavailable ||
      LiveCameraHealth.lowLight => true,
      _ => false,
    };
    return Semantics(
      liveRegion: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            alert ? Icons.warning_amber_rounded : Icons.videocam_outlined,
            size: 20,
            color: alert
                ? ListenVisionColors.amber
                : ListenVisionColors.secondaryText,
          ),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  health.title,
                  style: compact
                      ? Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        )
                      : Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  health.cameraStatus,
                  style:
                      (compact ? Theme.of(context).textTheme.bodySmall : null)
                          ?.copyWith(color: ListenVisionColors.secondaryText) ??
                      const TextStyle(color: ListenVisionColors.secondaryText),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricRow extends StatelessWidget {
  const _MetricRow(this.left, this.right);
  final (String, String) left, right;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: _Metric(label: left.$1, value: left.$2),
      ),
      const SizedBox(width: Space.xs),
      Expanded(
        child: _Metric(label: right.$1, value: right.$2),
      ),
    ],
  );
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});
  final String label, value;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$label, $value',
    excludeSemantics: true,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: ListenVisionColors.surface,
        borderRadius: BorderRadius.circular(Space.sm),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.sm,
          vertical: Space.xs,
        ),
        child: Row(
          spacing: Space.xs,
          children: [
            Expanded(
              flex: 3,
              child: Text(
                label,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: ListenVisionColors.secondaryText,
                ),
              ),
            ),
            Flexible(
              flex: 2,
              child: Text(
                value == 'Unavailable' ? '—' : value,
                textAlign: TextAlign.end,
                style: Theme.of(
                  context,
                ).textTheme.labelLarge?.copyWith(fontSize: 14),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class DeveloperDetails extends StatelessWidget {
  const DeveloperDetails({
    super.key,
    required this.diagnostics,
    required this.health,
    required this.section,
  });

  final GuidanceDiagnostics diagnostics;
  final LiveCameraHealth health;
  final DeveloperSection section;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: diagnostics,
    builder: (context, _) {
      final frame = health.hasCurrentView ? diagnostics.latestFrame : null;
      final obstacle = frame?.decision?.observation;
      final events = frame?.audioEvents;
      final lastStatus = events == null || events.isEmpty
          ? null
          : events.last.status;
      final audio = switch (lastStatus) {
        'request_accepted' => 'Accepted by TTS',
        'speak_invoked' => 'Submitted to TTS',
        'requested' => 'Queued for speech',
        'cancel_requested' => 'Cancellation requested',
        'suppressed' => 'Suppressed',
        'superseded' => 'Superseded by a newer frame',
        'failed' => 'Request failed',
        final value? => value.replaceAll('_', ' '),
        null => frame == null ? 'Unavailable' : 'No request',
      };
      final method = switch (obstacle?.distanceMethod) {
        DistanceMethod.referenceHeight => 'Reference height',
        DistanceMethod.groundContact => 'Ground contact',
        _ => 'Unavailable',
      };
      final playback = health.hasCurrentView
          ? diagnostics.platformSpeechEvent
          : null;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (section == DeveloperSection.selection)
            _DiagnosticGroup('Selected obstacle', [
              ('Selection', obstacle?.category ?? 'No current selection'),
              (
                'Direction',
                obstacle == null ? 'Unavailable' : obstacleDirection(obstacle),
              ),
              (
                'Estimated proximity',
                obstacle == null ? 'Unavailable' : obstacleProximity(obstacle),
              ),
              (
                'Estimated distance',
                obstacle == null ? 'Unavailable' : estimatedDistance(obstacle),
              ),
              (
                'Confidence',
                obstacle == null
                    ? 'Unavailable'
                    : '${(obstacle.detection.confidence * 100).round()}%',
              ),
              ('Distance method', method),
              (
                'Upper bound',
                obstacle?.distanceMeters == null
                    ? 'Unavailable'
                    : obstacle!.distanceIsUpperBound
                    ? 'Yes'
                    : 'No',
              ),
              ('Temporal state', frame?.temporalState ?? 'Unavailable'),
            ]),
          if (section == DeveloperSection.frames) ...[
            _DiagnosticGroup('Frame timing', [
              ('Frame', frame?.frameId.toString() ?? 'Unavailable'),
              ('Preprocessing', _ms(frame?.preprocessingUs)),
              ('Input tensor copy', _ms(frame?.tensorPackingUs)),
              ('Inference (native invoke)', _ms(frame?.inferenceCallUs)),
              ('Output tensor view', _ms(frame?.outputReadUs)),
              ('Decode and NMS', _ms(frame?.postprocessingUs)),
              ('Worker processing', _ms(frame?.workerTotalUs)),
              ('Worker round trip', _ms(frame?.workerRoundtripUs)),
              ('Guidance processing', _ms(frame?.guidanceUs)),
              ('Selection', _ms(frame?.selectionUs)),
              (
                'Total (app receipt to processing complete)',
                _ms(frame?.totalUs),
              ),
              (
                'App receipt to speech request',
                _ms(frame?.receiveToAudioRequestUs),
              ),
            ]),
            _DiagnosticGroup('Frame counters', [
              ('Received', '${diagnostics.receivedFrames}'),
              ('Processed', '${diagnostics.processedFrames}'),
              ('Dropped', '${diagnostics.droppedFrames}'),
              ('Failed', '${diagnostics.failedFrames}'),
              ('Discarded', '${diagnostics.discardedFrames}'),
              (
                'Detections (post-NMS)',
                frame?.detectionCount.toString() ?? 'Unavailable',
              ),
              (
                'Luminance (0–255)',
                frame == null
                    ? 'Unavailable'
                    : (diagnostics.meanLuminance?.round().toString() ??
                          'Unavailable'),
              ),
            ]),
            _DiagnosticGroup('About the measurements', [
              ('Calibration', 'Provisional Samsung profile'),
              (
                'Guides',
                '30–70% image corridor. Estimated 1.5 m, 3 m and 5 m.',
              ),
              ('Processed FPS', 'Smoothed over processed frames'),
              ('Drop percentage', 'Share of delivered camera callbacks'),
              if (diagnostics.executor == 'nnapi')
                ('NNAPI', 'Some operations may run on the CPU'),
            ]),
          ],
          if (section == DeveloperSection.audio)
            _DiagnosticGroup('Speech and playback', [
              ('Frame audio request', audio),
              (
                'Suppression reason',
                frame?.suppressionReason.replaceAll('_', ' ') ?? 'Unavailable',
              ),
              (
                'Platform TTS event (unattributed)',
                playback?.status.replaceAll('_', ' ') ?? 'Unavailable',
              ),
              ('Audible playback', 'Unverified'),
            ]),
        ],
      );
    },
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.label);
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(label, style: Theme.of(context).textTheme.titleMedium),
  );
}

class _DiagnosticGroup extends StatelessWidget {
  const _DiagnosticGroup(this.title, this.fields);
  final String title;
  final List<(String, String)> fields;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Space.lg),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.xs,
      children: [
        _SectionTitle(title),
        for (final (label, value) in fields)
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '$label  ',
                  style: const TextStyle(
                    color: ListenVisionColors.secondaryText,
                  ),
                ),
                TextSpan(
                  text: value,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

class _BrandHeader extends StatelessWidget {
  const _BrandHeader();

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    label: 'ListenVision developer diagnostics',
    excludeSemantics: true,
    child: Row(
      spacing: Space.sm,
      children: [
        const ListenVisionMark(size: 36),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'ListenVision',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(
                'Developer view',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: ListenVisionColors.secondaryText,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
