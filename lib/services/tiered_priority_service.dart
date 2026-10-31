import '../models/guidance_decision.dart';
import '../models/obstacle_category.dart';
import '../models/obstacle_observation.dart';
import '../utils/position_utils.dart';
import '../utils/proximity_utils.dart';
import 'obstacle_priority_service.dart';

/// Common interface so guidance can switch between selection policies, and
/// so offline evaluation can compare them on identical recorded frames.
abstract class PriorityPolicy {
  String get name;
  GuidanceDecision? selectPriority(List<ObstacleObservation> observations);
}

/// The original additive score (object + proximity + position weights).
class AdditivePriorityPolicy implements PriorityPolicy {
  final ObstaclePriorityService _service;
  const AdditivePriorityPolicy([this._service = const ObstaclePriorityService()]);

  @override
  String get name => 'additive';

  @override
  GuidanceDecision? selectPriority(List<ObstacleObservation> observations) =>
      _service.selectPriority(observations);
}

/// Lexicographic rule from the proposal (Section 3.7):
/// 1. nearer proximity band wins; 2. higher severity tier (Table 3.3) wins;
/// 3. larger image area wins; 4. higher confidence wins.
/// Unknown proximity ranks below every measured band, so a measured hazard is
/// never displaced by an object whose distance could not be estimated.
class TieredPriorityPolicy implements PriorityPolicy {
  const TieredPriorityPolicy();

  @override
  String get name => 'tiered';

  static int proximityTier(ProximityLevel level) => switch (level) {
    ProximityLevel.veryClose => 3,
    ProximityLevel.nearby => 2,
    ProximityLevel.far => 1,
    ProximityLevel.unknown => 0,
  };

  static bool _valid(ObstacleObservation observation) {
    final d = observation.detection;
    return observation.category != null &&
        d.className.trim().isNotEmpty &&
        d.confidence.isFinite &&
        d.confidence >= 0 &&
        d.confidence <= 1 &&
        [d.x, d.y, d.width, d.height].every(
          (value) => value.isFinite && value >= 0 && value <= 1,
        ) &&
        d.width > 0 &&
        d.height > 0;
  }

  /// Positive when [a] outranks [b].
  static int compare(ObstacleObservation a, ObstacleObservation b) {
    final tier = proximityTier(a.proximity) - proximityTier(b.proximity);
    if (tier != 0) return tier;
    final severity =
        (ObstacleCategory.severity[a.category] ?? 0) -
        (ObstacleCategory.severity[b.category] ?? 0);
    if (severity != 0) return severity;
    final area =
        a.detection.width * a.detection.height -
        b.detection.width * b.detection.height;
    if (area != 0) return area > 0 ? 1 : -1;
    final confidence = a.detection.confidence - b.detection.confidence;
    if (confidence != 0) return confidence > 0 ? 1 : -1;
    return 0;
  }

  @override
  GuidanceDecision? selectPriority(List<ObstacleObservation> observations) {
    ObstacleObservation? best;
    for (final observation in observations) {
      if (!_valid(observation)) continue;
      // Exact ties keep the first observation, matching the additive policy.
      if (best == null || compare(observation, best) > 0) best = observation;
    }
    if (best == null) return null;
    final category = best.category!;
    return GuidanceDecision(
      observation: best,
      // Encoded rank for logging: tier, then severity (not an additive score).
      score:
          proximityTier(best.proximity) * 10 +
          (ObstacleCategory.severity[category] ?? 0),
      message: '$category ${PositionUtils.toReadableText(best.position)}',
    );
  }
}
