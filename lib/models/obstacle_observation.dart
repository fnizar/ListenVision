import '../utils/position_utils.dart';
import '../utils/proximity_utils.dart';
import 'detection.dart';
import 'obstacle_category.dart';

/// Whether distance was estimated, or why an estimate is unavailable.
enum DistanceStatus {
  estimated,
  uncalibrated,
  unsupportedClass,
  unreliableGeometry,
}

/// Which geometric method produced an estimated distance.
enum DistanceMethod { none, referenceHeight, groundContact }

/// How a detection can be interpreted for guidance.
///
/// Keeps the original detection without duplicating its geometry or confidence.
/// An estimated distance is approximate, not a ground-truth measurement.
class ObstacleObservation {
  final Detection detection;

  /// Canonical guidance category; the detection retains the raw COCO label.
  /// Null means unsupported and must never be selected for guidance.
  String? get category => ObstacleCategory.fromCoco(detection.className);
  final HorizontalPosition position;
  final double? distanceMeters;
  final ProximityLevel proximity;
  final DistanceStatus distanceStatus;
  final DistanceMethod distanceMethod;

  /// True when the box is cut off by the frame edge, so the real object is at
  /// most [distanceMeters] away (it is probably closer). Safe-side estimate.
  final bool distanceIsUpperBound;

  ObstacleObservation({
    required this.detection,
    required this.position,
    required this.distanceMeters,
    required this.proximity,
    required this.distanceStatus,
    this.distanceMethod = DistanceMethod.none,
    this.distanceIsUpperBound = false,
  }) {
    final distance = distanceMeters;
    if (distanceStatus == DistanceStatus.estimated) {
      if (distance == null ||
          !distance.isFinite ||
          distance <= 0 ||
          proximity == ProximityLevel.unknown) {
        throw ArgumentError(
          'Estimated distance must be finite and positive with known proximity.',
        );
      }
    } else if (distance != null || proximity != ProximityLevel.unknown) {
      throw ArgumentError(
        'Unavailable distance must be null with unknown proximity.',
      );
    }
  }
}

/// Immutable observations and image context for one processed camera frame.
class ObstacleObservationBatch {
  /// A defensive, unmodifiable copy; later source-list changes cannot affect it.
  final List<ObstacleObservation> observations;

  /// When the application received the frame, not the sensor capture timestamp.
  final DateTime receivedAt;

  /// Upright image dimensions before model resizing or letterboxing.
  final int uprightImageWidth;
  final int uprightImageHeight;

  ObstacleObservationBatch({
    required List<ObstacleObservation> observations,
    required this.receivedAt,
    required this.uprightImageWidth,
    required this.uprightImageHeight,
  }) : observations = List<ObstacleObservation>.unmodifiable(observations) {
    if (uprightImageWidth <= 0 || uprightImageHeight <= 0) {
      throw ArgumentError('Upright image dimensions must be positive.');
    }
  }
}
