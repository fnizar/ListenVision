import '../models/detection.dart';
import '../models/distance_calibration.dart';
import '../models/obstacle_observation.dart';
import '../models/obstacle_category.dart';
import '../utils/proximity_utils.dart';
import 'obstacle_filter.dart';
import 'distance_service.dart';

/// Synchronously interprets post-NMS detections without owning frame resources.
class GuidanceCoordinator {
  final DistanceCalibration? calibration;

  const GuidanceCoordinator({this.calibration});

  ObstacleObservationBatch createObservations(
    List<Detection> detections,
    DateTime receivedAt,
    int uprightImageWidth,
    int uprightImageHeight,
  ) {
    final obstacles = ObstacleFilter.filterRelevantObstacles(detections);
    return ObstacleObservationBatch(
      observations: obstacles
          .map((detection) => _createObservation(detection, uprightImageHeight))
          .toList(),
      receivedAt: receivedAt,
      uprightImageWidth: uprightImageWidth,
      uprightImageHeight: uprightImageHeight,
    );
  }

  ObstacleObservation _createObservation(Detection detection, int imageHeight) {
    double? distance;
    var status = DistanceStatus.uncalibrated;
    final config = calibration;
    if (config != null) {
      final referenceHeight =
          config.supportedClassHeights[ObstacleCategory.fromCoco(
            detection.className,
          )];
      if (referenceHeight == null) {
        status = DistanceStatus.unsupportedClass;
      } else {
        status = DistanceStatus.unreliableGeometry;
        // Reject invalid boxes and possible truncation at any image edge.
        // Interior boxes can still be occluded; this is not a visibility proof.
        final valid =
            [
              detection.x,
              detection.y,
              detection.width,
              detection.height,
            ].every((value) => value.isFinite && value >= 0 && value <= 1) &&
            detection.width > 0 &&
            detection.height > 0 &&
            detection.x - detection.width / 2 > 0 &&
            detection.x + detection.width / 2 < 1 &&
            detection.y - detection.height / 2 > 0 &&
            detection.y + detection.height / 2 < 1;
        if (valid) {
          distance = DistanceService.estimateDistance(
            referenceHeightMeters: referenceHeight,
            focalLengthPixels: config.focalLengthPixels,
            boundingBoxHeightPixels: detection.height * imageHeight,
          );
          if (distance != null) status = DistanceStatus.estimated;
        }
      }
    }
    return ObstacleObservation(
      detection: detection,
      position: detection.getHorizontalPosition(1.0),
      distanceMeters: distance,
      proximity: distance == null
          ? ProximityLevel.unknown
          : ProximityUtils.fromDistance(distance),
      distanceStatus: status,
    );
  }
}
