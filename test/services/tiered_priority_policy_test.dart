import 'package:flutter_test/flutter_test.dart';
import 'package:listenvision/models/detection.dart';
import 'package:listenvision/models/obstacle_observation.dart';
import 'package:listenvision/services/tiered_priority_service.dart';
import 'package:listenvision/utils/position_utils.dart';
import 'package:listenvision/utils/proximity_utils.dart';

ObstacleObservation observation(
  String label,
  ProximityLevel proximity, {
  double area = 0.04,
  double confidence = 0.9,
}) {
  final side = area <= 0 ? 0.0 : (area < 1 ? area : 1.0);
  return ObstacleObservation(
    detection: Detection(
      className: label,
      confidence: confidence,
      x: 0.5,
      y: 0.5,
      width: 0.2,
      height: side / 0.2 > 1 ? 1 : side / 0.2,
    ),
    position: HorizontalPosition.center,
    distanceMeters: proximity == ProximityLevel.unknown ? null : 2,
    proximity: proximity,
    distanceStatus: proximity == ProximityLevel.unknown
        ? DistanceStatus.uncalibrated
        : DistanceStatus.estimated,
  );
}

void main() {
  const policy = TieredPriorityPolicy();

  test('worked example 1: proximity dominates severity', () {
    final chair = observation('chair', ProximityLevel.nearby);
    final stairs = observation('stairs', ProximityLevel.veryClose);
    expect(policy.selectPriority([chair, stairs])!.observation, same(stairs));
    final farStairs = observation('stairs', ProximityLevel.far);
    final nearChair = observation('chair', ProximityLevel.veryClose);
    expect(
      policy.selectPriority([farStairs, nearChair])!.observation,
      same(nearChair),
    );
  });

  test('worked example 2: severity breaks a same-band tie', () {
    final chair = observation('chair', ProximityLevel.nearby);
    final person = observation('person', ProximityLevel.nearby);
    expect(policy.selectPriority([chair, person])!.observation, same(person));
    final car = observation('car', ProximityLevel.nearby);
    expect(policy.selectPriority([person, car])!.observation, same(car));
  });

  test('larger area then confidence break remaining ties', () {
    final small = observation('chair', ProximityLevel.nearby, area: 0.02);
    final large = observation('chair', ProximityLevel.nearby, area: 0.08);
    expect(policy.selectPriority([small, large])!.observation, same(large));
    final low = observation('chair', ProximityLevel.nearby, confidence: 0.7);
    final high = observation('chair', ProximityLevel.nearby, confidence: 0.8);
    expect(policy.selectPriority([low, high])!.observation, same(high));
    final first = observation('chair', ProximityLevel.nearby);
    final twin = observation('chair', ProximityLevel.nearby);
    expect(policy.selectPriority([first, twin])!.observation, same(first));
  });

  test('unknown distance never outranks a measured obstacle', () {
    final unknownStairs = observation('stairs', ProximityLevel.unknown);
    final farChair = observation('chair', ProximityLevel.far);
    expect(
      policy.selectPriority([unknownStairs, farChair])!.observation,
      same(farChair),
    );
  });

  test('unsupported labels and empty input produce no decision', () {
    expect(policy.selectPriority([]), isNull);
    expect(
      policy.selectPriority([observation('banana', ProximityLevel.veryClose)]),
      isNull,
    );
  });

  test('message names category and direction', () {
    final decision = policy.selectPriority([
      observation('glass door', ProximityLevel.nearby),
    ])!;
    expect(decision.message, 'door ahead');
    expect(decision.score, 22);
  });

  test('additive policy still handles new categories', () {
    const additive = AdditivePriorityPolicy();
    final decision = additive.selectPriority([
      observation('stairs', ProximityLevel.nearby),
      observation('trash bin', ProximityLevel.nearby),
    ])!;
    expect(decision.observation.category, 'stairs');
  });
}
