import 'package:flutter_test/flutter_test.dart';
import 'package:listenvision/models/detection.dart';
import 'package:listenvision/models/obstacle_observation.dart';
import 'package:listenvision/services/guidance_coordinator.dart';
import 'package:listenvision/utils/position_utils.dart';
import 'package:listenvision/utils/proximity_utils.dart';

void main() {
  const coordinator = GuidanceCoordinator();
  final receivedAt = DateTime.utc(2026, 10, 4);
  Detection detection(String label, double x) => Detection(
    className: label,
    confidence: 0.8,
    x: x,
    y: 0.5,
    width: 0.1,
    height: 0.2,
  );

  test('filters irrelevant classes without mutating detections', () {
    final person = detection('person', 0.2);
    final chair = detection('chair', 0.5);
    final book = detection('book', 0.8);
    final input = [person, book, chair];
    final batch = coordinator.createObservations(input, receivedAt, 480, 640);
    expect(batch.observations.map((o) => o.detection), [person, chair]);
    expect(input, [person, book, chair]);
    expect(batch.receivedAt, receivedAt);
    expect(batch.uprightImageWidth, 480);
    expect(batch.uprightImageHeight, 640);
  });

  test('uses existing position boundaries', () {
    final batch = coordinator.createObservations(
      [
        0.0,
        0.329,
        0.33,
        0.5,
        0.66,
        0.661,
        1.0,
      ].map((x) => detection('chair', x)).toList(),
      receivedAt,
      480,
      640,
    );
    expect(batch.observations.map((o) => o.position), [
      HorizontalPosition.left,
      HorizontalPosition.left,
      HorizontalPosition.center,
      HorizontalPosition.center,
      HorizontalPosition.center,
      HorizontalPosition.right,
      HorizontalPosition.right,
    ]);
  });

  test('empty frame does not retain previous observations', () {
    coordinator.createObservations(
      [detection('chair', 0.5)],
      receivedAt,
      480,
      640,
    );
    final batch = coordinator.createObservations([], receivedAt, 480, 640);
    expect(batch.observations, isEmpty);
    expect(batch.receivedAt, receivedAt);
  });

  test('distance remains explicitly unknown and uncalibrated', () {
    final batch = coordinator.createObservations(
      [detection('person', 0.5)],
      receivedAt,
      480,
      640,
    );
    final observation = batch.observations.single;
    expect(observation.distanceMeters, isNull);
    expect(observation.proximity, ProximityLevel.unknown);
    expect(observation.distanceStatus, DistanceStatus.uncalibrated);
    expect(() => batch.observations.clear(), throwsUnsupportedError);
  });
}
