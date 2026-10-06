import 'package:flutter_test/flutter_test.dart';
import 'package:listenvision/models/detection.dart';
import 'package:listenvision/models/distance_calibration.dart';
import 'package:listenvision/models/obstacle_observation.dart';
import 'package:listenvision/services/distance_service.dart';
import 'package:listenvision/services/guidance_coordinator.dart';
import 'package:listenvision/utils/proximity_utils.dart';

void main() {
  Detection detection(String label, {double height = 0.5, double y = 0.5}) =>
      Detection(
        className: label,
        confidence: 0.9,
        x: 0.5,
        y: y,
        width: 0.2,
        height: height,
      );
  // Synthetic fixtures only; these are not Samsung calibration measurements.
  final calibration = DistanceCalibration(
    identifier: 'test',
    focalLengthPixels: 600,
    supportedClassHeights: {'person': 1.8, 'chair': 1.0},
  );
  final coordinator = GuidanceCoordinator(calibration: calibration);
  ObstacleObservation observe(GuidanceCoordinator service, Detection target) =>
      service
          .createObservations([target], DateTime.utc(2026), 480, 800)
          .observations
          .single;

  test('pinhole formula uses physical height and pixels', () {
    expect(
      DistanceService.estimateDistance(
        referenceHeightMeters: 1.8,
        focalLengthPixels: 600,
        boundingBoxHeightPixels: 400,
      ),
      closeTo(2.7, 1e-12),
    );
  });
  test('each distance input rejects invalid values', () {
    for (final invalid in [
      double.nan,
      double.infinity,
      double.negativeInfinity,
      0.0,
      -1.0,
    ]) {
      for (var input = 0; input < 3; input++) {
        final values = [1.8, 600.0, 400.0];
        values[input] = invalid;
        expect(
          DistanceService.estimateDistance(
            referenceHeightMeters: values[0],
            focalLengthPixels: values[1],
            boundingBoxHeightPixels: values[2],
          ),
          isNull,
        );
      }
    }
    expect(
      DistanceService.estimateDistance(
        referenceHeightMeters: 1e308,
        focalLengthPixels: 1e308,
        boundingBoxHeightPixels: 1,
      ),
      isNull,
    );
  });
  test('coordinator uses upright height and sets estimated proximity', () {
    final result = observe(coordinator, detection('person'));
    expect(result.distanceMeters, closeTo(2.7, 1e-12));
    expect(result.distanceStatus, DistanceStatus.estimated);
    expect(result.proximity, ProximityLevel.nearby);
  });
  test('unavailable states have null distance and unknown proximity', () {
    final cases = [
      (
        observe(const GuidanceCoordinator(), detection('person')),
        DistanceStatus.uncalibrated,
      ),
      (observe(coordinator, detection('car')), DistanceStatus.unsupportedClass),
      (
        observe(coordinator, detection('chair', height: double.nan)),
        DistanceStatus.unreliableGeometry,
      ),
      (
        observe(coordinator, detection('chair', height: 0)),
        DistanceStatus.unreliableGeometry,
      ),
      (
        observe(coordinator, detection('chair', y: 0.25)),
        DistanceStatus.unreliableGeometry,
      ),
    ];
    for (final (result, status) in cases) {
      expect(result.distanceMeters, isNull);
      expect(result.proximity, ProximityLevel.unknown);
      expect(result.distanceStatus, status);
    }
  });
  test('proximity boundaries and invalid distances', () {
    expect(ProximityUtils.fromDistance(1.5), ProximityLevel.veryClose);
    expect(ProximityUtils.fromDistance(1.5001), ProximityLevel.nearby);
    expect(ProximityUtils.fromDistance(3), ProximityLevel.nearby);
    expect(ProximityUtils.fromDistance(3.0001), ProximityLevel.far);
    for (final invalid in [double.nan, double.infinity, -1.0, 0.0]) {
      expect(ProximityUtils.fromDistance(invalid), ProximityLevel.unknown);
    }
  });
  test('calibration defensively copies heights and rejects invalid inputs', () {
    final source = {'person': 1.8};
    final config = DistanceCalibration(
      identifier: 'test',
      focalLengthPixels: 600,
      supportedClassHeights: source,
    );
    source['person'] = 2;
    expect(config.supportedClassHeights['person'], 1.8);
    expect(() => config.supportedClassHeights.clear(), throwsUnsupportedError);
    expect(
      () => DistanceCalibration(
        identifier: 'test',
        focalLengthPixels: double.nan,
        supportedClassHeights: {},
      ),
      throwsArgumentError,
    );
    expect(
      () => DistanceCalibration(
        identifier: 'test',
        focalLengthPixels: 600,
        supportedClassHeights: {'chair': 0},
      ),
      throwsArgumentError,
    );
  });
}
