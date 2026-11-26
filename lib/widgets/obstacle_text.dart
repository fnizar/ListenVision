import '../models/obstacle_observation.dart';
import '../utils/position_utils.dart';
import '../utils/proximity_utils.dart';

String obstacleDirection(ObstacleObservation obstacle) =>
    PositionUtils.toReadableText(obstacle.position);

String obstacleProximity(ObstacleObservation obstacle) =>
    ProximityUtils.toReadableText(obstacle.proximity);

String estimatedDistance(ObstacleObservation obstacle) {
  final distance = obstacle.distanceMeters;
  if (distance == null) return 'Distance unavailable';
  final value = distance.toStringAsFixed(1);
  return obstacle.distanceIsUpperBound
      ? 'Estimated at most $value m'
      : 'About $value m';
}
