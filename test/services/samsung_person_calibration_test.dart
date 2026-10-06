import 'package:flutter_test/flutter_test.dart';
import 'package:listenvision/models/detection.dart';
import 'package:listenvision/models/distance_calibration.dart';
import 'package:listenvision/models/obstacle_observation.dart';
import 'package:listenvision/services/guidance_coordinator.dart';
import 'package:listenvision/utils/proximity_utils.dart';

void main() {
  final calibrated = GuidanceCoordinator(
    calibration: DistanceCalibration.samsungPerson,
  );
  ObstacleObservation observe(
    GuidanceCoordinator coordinator,
    String label,
    double distance,
  ) {
    // Construct an interior box with the height implied by the supplied profile.
    final height = (1.7 * 204 / distance) / 720;
    final detection = Detection(
      className: label,
      confidence: 0.9,
      x: 0.5,
      y: 0.5,
      width: 0.2,
      height: height,
    );
    return coordinator
        .createObservations([detection], DateTime.utc(2026), 480, 720)
        .observations
        .single;
  }

  test('Samsung profile estimates person distance from upright pixels', () {
    final result = observe(calibrated, 'person', 2);
    expect(result.distanceMeters, closeTo(2, 1e-12));
    expect(result.distanceStatus, DistanceStatus.estimated);
    expect(result.proximity, ProximityLevel.nearby);
    expect(DistanceCalibration.samsungPerson.supportedClassHeights, {
      'person': 1.7,
    });
    expect(DistanceCalibration.samsungPerson.focalLengthPixels, 204);
  });
  test('unsupported chair remains unknown', () {
    final result = observe(calibrated, 'chair', 2);
    expect(result.distanceMeters, isNull);
    expect(result.proximity, ProximityLevel.unknown);
    expect(result.distanceStatus, DistanceStatus.unsupportedClass);
  });
  test('missing calibration remains unknown', () {
    final result = observe(const GuidanceCoordinator(), 'person', 2);
    expect(result.distanceMeters, isNull);
    expect(result.proximity, ProximityLevel.unknown);
    expect(result.distanceStatus, DistanceStatus.uncalibrated);
  });
  test('calibrated proximity boundaries remain unchanged', () {
    for (final entry in {
      1.5: ProximityLevel.veryClose,
      1.5001: ProximityLevel.nearby,
      3.0: ProximityLevel.nearby,
      3.0001: ProximityLevel.far,
    }.entries) {
      final result = observe(calibrated, 'person', entry.key);
      expect(result.distanceMeters, closeTo(entry.key, 1e-12));
      expect(result.proximity, entry.value);
    }
  });
}
