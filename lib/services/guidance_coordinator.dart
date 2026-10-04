import '../models/detection.dart';
import '../models/obstacle_observation.dart';
import '../utils/proximity_utils.dart';
import 'obstacle_filter.dart';

/// Synchronously interprets post-NMS detections without owning frame resources.
class GuidanceCoordinator {
  const GuidanceCoordinator();

  ObstacleObservationBatch createObservations(
    List<Detection> detections,
    DateTime receivedAt,
    int uprightImageWidth,
    int uprightImageHeight,
  ) {
    final obstacles = ObstacleFilter.filterRelevantObstacles(detections);
    return ObstacleObservationBatch(
      observations: obstacles
          .map(
            (detection) => ObstacleObservation(
              detection: detection,
              position: detection.getHorizontalPosition(1.0),
              distanceMeters: null,
              proximity: ProximityLevel.unknown,
              distanceStatus: DistanceStatus.uncalibrated,
            ),
          )
          .toList(),
      receivedAt: receivedAt,
      uprightImageWidth: uprightImageWidth,
      uprightImageHeight: uprightImageHeight,
    );
  }
}
