import 'obstacle_observation.dart';

/// One selected obstacle and its explainable additive risk score.
class GuidanceDecision {
  final ObstacleObservation observation;
  final int score;

  /// Descriptive placeholder only; it is not a movement instruction.
  final String message;

  const GuidanceDecision({
    required this.observation,
    required this.score,
    required this.message,
  });
}
