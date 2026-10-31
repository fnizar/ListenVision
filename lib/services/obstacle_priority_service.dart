import '../models/guidance_decision.dart';
import '../models/obstacle_observation.dart';
import '../utils/position_utils.dart';
import '../utils/proximity_utils.dart';

/// Stateless rules: object importance + proximity + horizontal position.
class ObstaclePriorityService {
  const ObstaclePriorityService();

  static const _objectWeights = <String, int>{
    'person': 5,
    'vehicle': 5,
    'bicycle': 4,
    'chair': 2,
    'table': 2,
    'stairs': 5,
    'door': 3,
    'pole': 3,
    'trash bin': 2,
    'wall': 2,
  };

  /// Selects one valid observation without sorting or modifying the input.
  /// Equal scores use confidence; an exact tie keeps the first observation.
  GuidanceDecision? selectPriority(List<ObstacleObservation> observations) {
    GuidanceDecision? selected;
    for (final observation in observations) {
      final detection = observation.detection;
      final category = observation.category;
      if (category == null) continue;
      // Detection's constructor does not validate its normalised contract.
      if (detection.className.trim().isEmpty ||
          !detection.confidence.isFinite ||
          detection.confidence < 0 ||
          detection.confidence > 1 ||
          ![
            detection.x,
            detection.y,
            detection.width,
            detection.height,
          ].every((value) => value.isFinite && value >= 0 && value <= 1) ||
          detection.width == 0 ||
          detection.height == 0) {
        continue;
      }
      final proximityScore = switch (observation.proximity) {
        ProximityLevel.veryClose => 5,
        ProximityLevel.nearby => 3,
        ProximityLevel.far => 1,
        ProximityLevel.unknown => 0,
      };
      final positionScore = observation.position == HorizontalPosition.center
          ? 3
          : 1;
      final score =
          // Preserve the established motorcycle importance within the vehicle group.
          (category == 'vehicle' && detection.className == 'motorcycle'
              ? 4
              : (_objectWeights[category] ?? 1)) +
          proximityScore +
          positionScore;
      if (selected == null ||
          score > selected.score ||
          (score == selected.score &&
              detection.confidence >
                  selected.observation.detection.confidence)) {
        selected = GuidanceDecision(
          observation: observation,
          score: score,
          message:
              '$category '
              '${PositionUtils.toReadableText(observation.position)}',
        );
      }
    }
    return selected;
  }
}
