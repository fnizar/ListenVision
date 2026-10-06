import 'package:flutter_test/flutter_test.dart';
import 'package:listenvision/models/detection.dart';
import 'package:listenvision/models/distance_calibration.dart';
import 'package:listenvision/models/obstacle_observation.dart';
import 'package:listenvision/services/guidance_coordinator.dart';
import 'package:listenvision/services/obstacle_priority_service.dart';
import 'package:listenvision/utils/proximity_utils.dart';

void main() {
  final coordinator = GuidanceCoordinator(
    calibration: DistanceCalibration.samsungPerson,
  );
  const priority = ObstaclePriorityService();
  Detection person(double distance) => Detection(
    className: 'person',
    confidence: 0.9,
    x: 0.5,
    y: 0.5,
    width: 0.2,
    height: (1.7 * 204 / distance) / 720,
  );
  Detection chair() => Detection(
    className: 'chair',
    confidence: 0.99,
    x: 0.5,
    y: 0.5,
    width: 0.2,
    height: 0.3,
  );
  ObstacleObservationBatch batch(
    List<Detection> detections, {
    GuidanceCoordinator? service,
  }) => (service ?? coordinator).createObservations(
    detections,
    DateTime.utc(2026),
    480,
    720,
  );

  test('multiple observations produce one higher-risk decision', () {
    final near = person(1.4);
    final observations = batch([chair(), person(4), near]);
    expect(observations.observations, hasLength(3));
    final decision = priority.selectPriority(observations.observations)!;
    expect(decision.observation.detection, same(near));
    expect(decision.score, 13);
    expect(decision.message, 'person ahead');
  });
  test('empty current frame replaces previous decision with none', () {
    expect(priority.selectPriority(batch([person(2)]).observations), isNotNull);
    expect(priority.selectPriority(batch([]).observations), isNull);
  });
  test('unsupported class remains rankable without fake distance', () {
    final decision = priority.selectPriority(batch([chair()]).observations)!;
    expect(decision.score, 5);
    expect(decision.observation.distanceMeters, isNull);
    expect(decision.observation.proximity, ProximityLevel.unknown);
    expect(
      decision.observation.distanceStatus,
      DistanceStatus.unsupportedClass,
    );
  });
  test('uncalibrated person uses object and position scores', () {
    final decision = priority.selectPriority(
      batch([person(2)], service: const GuidanceCoordinator()).observations,
    )!;
    expect(decision.score, 8);
    expect(decision.observation.distanceMeters, isNull);
    expect(decision.observation.proximity, ProximityLevel.unknown);
  });
  test('calibrated person proximity contributes to score', () {
    for (final entry in {1.4: 13, 2.0: 11, 4.0: 9}.entries) {
      final decision = priority.selectPriority(
        batch([person(entry.key)]).observations,
      )!;
      expect(decision.score, entry.value);
      expect(decision.observation.distanceStatus, DistanceStatus.estimated);
    }
  });
}
