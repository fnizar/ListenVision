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
    final config = calibration;
    if (config == null) return _unavailable(detection, DistanceStatus.uncalibrated);
    final referenceHeight =
        config.supportedClassHeights[detection.className] ??
        config.supportedClassHeights[ObstacleCategory.fromLabel(
          detection.className,
        )];
    final ground = config.groundCameraHeightMeters;
    if (referenceHeight == null && ground == null) {
      return _unavailable(detection, DistanceStatus.unsupportedClass);
    }
    final valid =
        [
          detection.x,
          detection.y,
          detection.width,
          detection.height,
        ].every((value) => value.isFinite && value >= 0 && value <= 1) &&
        detection.width > 0 &&
        detection.height > 0;
    if (!valid) {
      return _unavailable(detection, DistanceStatus.unreliableGeometry);
    }
    // Boxes are clamped to the frame. A box cut off at the top or bottom shows
    // less than the object's real height, so the estimate is an upper bound:
    // the obstacle is at most this far away. Left/right cuts keep full height.
    const edgeTolerance = 0.002;
    final topCut = detection.y - detection.height / 2 <= edgeTolerance;
    final bottomCut = detection.y + detection.height / 2 >= 1 - edgeTolerance;
    double? distance;
    var method = DistanceMethod.none;
    var upperBound = false;
    if (referenceHeight != null) {
      distance = DistanceService.estimateDistance(
        referenceHeightMeters: referenceHeight,
        focalLengthPixels: config.focalLengthPixels,
        boundingBoxHeightPixels: detection.height * imageHeight,
      );
      method = DistanceMethod.referenceHeight;
      upperBound = topCut || bottomCut;
    } else if (ground != null) {
      final bottom = detection.y + detection.height / 2;
      distance = DistanceService.estimateGroundDistance(
        cameraHeightMeters: ground,
        focalLengthPixels: config.focalLengthPixels,
        pixelsBelowCentre: (bottom - 0.5) * imageHeight,
      );
      method = DistanceMethod.groundContact;
      // The object continues below the frame, so its ground contact is closer.
      upperBound = bottomCut;
    }
    if (distance == null) {
      return _unavailable(detection, DistanceStatus.unreliableGeometry);
    }
    return ObstacleObservation(
      detection: detection,
      position: detection.getHorizontalPosition(1.0),
      distanceMeters: distance,
      proximity: ProximityUtils.fromDistance(distance),
      distanceStatus: DistanceStatus.estimated,
      distanceMethod: method,
      distanceIsUpperBound: upperBound,
    );
  }

  ObstacleObservation _unavailable(Detection detection, DistanceStatus status) =>
      ObstacleObservation(
        detection: detection,
        position: detection.getHorizontalPosition(1.0),
        distanceMeters: null,
        proximity: ProximityLevel.unknown,
        distanceStatus: status,
      );
}
