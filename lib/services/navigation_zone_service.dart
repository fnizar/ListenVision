import 'package:flutter/foundation.dart';
import '../models/obstacle_observation.dart';
import '../utils/position_utils.dart';

enum NavigationZone { leftZone, walkingCorridor, rightZone, unknown }

enum NavigationRelevance { high, low, unknown }

/// Separate context; the original observation and priority score stay intact.
class NavigationZoneObservation {
  final ObstacleObservation observation;
  final NavigationZone zone;

  const NavigationZoneObservation(this.observation, this.zone);

  NavigationRelevance get relevance => switch (zone) {
    NavigationZone.walkingCorridor => NavigationRelevance.high,
    NavigationZone.leftZone ||
    NavigationZone.rightZone => NavigationRelevance.low,
    NavigationZone.unknown => NavigationRelevance.unknown,
  };
}

/// A configurable image-space corridor, not a physical safe-path estimate.
/// Box centres are used; side observations are retained, without tracking IDs.
class NavigationZoneService {
  final double corridorStart;
  final double corridorEnd;
  String? _lastLog;

  NavigationZoneService({this.corridorStart = 0.3, this.corridorEnd = 0.7}) {
    if (!corridorStart.isFinite ||
        !corridorEnd.isFinite ||
        corridorStart < 0 ||
        corridorEnd > 1 ||
        corridorStart >= corridorEnd) {
      throw ArgumentError(
        'Corridor bounds must satisfy 0 <= start < end <= 1.',
      );
    }
  }

  NavigationZone classify({
    required double centerPixels,
    required double imageWidth,
  }) {
    if (!centerPixels.isFinite ||
        !imageWidth.isFinite ||
        imageWidth <= 0 ||
        centerPixels < 0 ||
        centerPixels > imageWidth) {
      return NavigationZone.unknown;
    }
    // Both boundaries belong to the corridor consistently at every resolution.
    if (centerPixels < imageWidth * corridorStart) {
      return NavigationZone.leftZone;
    }
    if (centerPixels > imageWidth * corridorEnd) {
      return NavigationZone.rightZone;
    }
    return NavigationZone.walkingCorridor;
  }

  List<NavigationZoneObservation> analyze(ObstacleObservationBatch batch) {
    final contexts = List<NavigationZoneObservation>.unmodifiable([
      for (final observation in batch.observations)
        NavigationZoneObservation(
          observation,
          classify(
            centerPixels: observation.detection.x * batch.uprightImageWidth,
            imageWidth: batch.uprightImageWidth.toDouble(),
          ),
        ),
    ]);
    if (kDebugMode) {
      // Ignore detector ordering and confidence/coordinate jitter within a zone.
      final lines =
          contexts
              .map(
                (context) =>
                    'Object: ${context.observation.category ?? context.observation.detection.className}\n'
                    'Horizontal position: ${PositionUtils.toReadableText(context.observation.position)}\n'
                    'Zone: ${switch (context.zone) {
                      NavigationZone.walkingCorridor => 'walking corridor',
                      NavigationZone.leftZone => 'left zone (outside corridor)',
                      NavigationZone.rightZone => 'right zone (outside corridor)',
                      NavigationZone.unknown => 'unknown',
                    }}\nNavigation relevance: ${context.relevance.name}',
              )
              .toList()
            ..sort();
      final summary = lines.isEmpty ? 'none' : lines.join('\n\n');
      if (summary != _lastLog) {
        _lastLog = summary;
        debugPrint('Navigation Zone:\n$summary');
      }
    }
    return contexts;
  }
}
