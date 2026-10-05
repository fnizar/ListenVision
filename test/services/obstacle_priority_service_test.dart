import 'package:flutter_test/flutter_test.dart';
import 'package:listenvision/models/detection.dart';
import 'package:listenvision/models/obstacle_observation.dart';
import 'package:listenvision/services/obstacle_priority_service.dart';
import 'package:listenvision/utils/position_utils.dart';
import 'package:listenvision/utils/proximity_utils.dart';

ObstacleObservation obstacle(
  String label, {
  double confidence = 0.8,
  HorizontalPosition position = HorizontalPosition.center,
  ProximityLevel proximity = ProximityLevel.unknown,
}) => ObstacleObservation(
  detection: Detection(
    className: label,
    confidence: confidence,
    x: 0.5,
    y: 0.5,
    width: 0.2,
    height: 0.3,
  ),
  position: position,
  distanceMeters: proximity == ProximityLevel.unknown ? null : 1.0,
  proximity: proximity,
  distanceStatus: proximity == ProximityLevel.unknown
      ? DistanceStatus.uncalibrated
      : DistanceStatus.estimated,
);

void main() {
  const service = ObstaclePriorityService();
  test('higher additive risk wins over higher confidence', () {
    final chair = obstacle(
      'chair',
      confidence: 0.99,
      position: HorizontalPosition.left,
      proximity: ProximityLevel.far,
    );
    final person = obstacle(
      'person',
      confidence: 0.7,
      proximity: ProximityLevel.veryClose,
    );
    final input = [chair, person];
    final decision = service.selectPriority(input)!;
    expect(decision.observation, same(person));
    expect(decision.score, 13);
    expect(decision.message, 'person ahead');
    expect(input, [chair, person]);
  });
  test('empty list returns null', () {
    expect(service.selectPriority([]), isNull);
  });
  test('unknown proximity contributes zero', () {
    expect(service.selectPriority([obstacle('person')])!.score, 8);
    expect(service.selectPriority([obstacle('book')])!.score, 3);
  });
  test('same score uses confidence as tie breaker', () {
    final low = obstacle('car', confidence: 0.7);
    final high = obstacle('person', confidence: 0.9);
    expect(service.selectPriority([low, high])!.observation, same(high));
    expect(service.selectPriority([high, low])!.observation, same(high));
  });
  test('invalid observations return null and are skipped', () {
    final invalid = obstacle('person', confidence: double.nan);
    expect(service.selectPriority([invalid]), isNull);
    final valid = obstacle('chair');
    expect(service.selectPriority([invalid, valid])!.observation, same(valid));
  });
  test('table aliases and requested object weights are supported', () {
    for (final entry in {
      'person': 5,
      'car': 5,
      'bus': 5,
      'truck': 5,
      'stairs': 5,
      'bicycle': 4,
      'motorcycle': 4,
      'chair': 2,
      'table': 2,
      'dining table': 2,
    }.entries) {
      expect(
        service.selectPriority([
          obstacle(
            entry.key,
            position: HorizontalPosition.right,
            proximity: ProximityLevel.nearby,
          ),
        ])!.score,
        entry.value + 3 + 1,
      );
    }
  });
  test('exact score and confidence ties preserve first observation', () {
    final first = obstacle('person');
    expect(
      service.selectPriority([first, obstacle('car')])!.observation,
      same(first),
    );
  });
}
