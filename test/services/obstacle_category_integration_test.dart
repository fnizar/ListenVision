import 'package:flutter_test/flutter_test.dart';
import 'package:listenvision/models/detection.dart';
import 'package:listenvision/models/distance_calibration.dart';
import 'package:listenvision/models/obstacle_category.dart';
import 'package:listenvision/models/obstacle_observation.dart';
import 'package:listenvision/services/audio_guidance_service.dart';
import 'package:listenvision/services/guidance_coordinator.dart';
import 'package:listenvision/services/guidance_diagnostics.dart';
import 'package:listenvision/services/obstacle_priority_service.dart';

Detection detected(String label, {double x = 0.5}) => Detection(
  className: label,
  confidence: 0.9,
  x: x,
  y: 0.5,
  width: 0.2,
  height: 0.4,
);

void main() {
  final coordinator = GuidanceCoordinator(
    calibration: DistanceCalibration.samsungPerson,
  );
  const priority = ObstaclePriorityService();
  final now = DateTime.utc(2026);
  for (final entry in {
    'person': 'person',
    'chair': 'chair',
    'dining table': 'table',
    'bicycle': 'bicycle',
    'car': 'vehicle',
    'bus': 'vehicle',
    'truck': 'vehicle',
    'motorcycle': 'vehicle',
  }.entries) {
    test('${entry.key} flows into canonical ${entry.value} guidance', () {
      final raw = detected(entry.key);
      final batch = coordinator.createObservations([raw], now, 480, 720);
      final observation = batch.observations.single;
      expect(observation.detection, same(raw));
      expect(observation.category, entry.value);
      final decision = priority.selectPriority(batch.observations)!;
      expect(decision.message, '${entry.value} ahead');
      final message = AudioGuidancePolicy().messageFor(decision);
      final title =
          '${entry.value[0].toUpperCase()}${entry.value.substring(1)}';
      expect(
        message,
        entry.key == 'person' ? '$title ahead, very close' : '$title ahead',
      );
      expect(
        observation.distanceStatus,
        entry.key == 'person'
            ? DistanceStatus.estimated
            : DistanceStatus.unsupportedClass,
      );
      final output = GuidanceDiagnostics().cycle(
        decision,
        audioAction: 'request_accepted',
        audioMessage: message,
      )!;
      expect(output, contains('Raw detector class: ${entry.key}'));
      expect(output, contains('ListenVision category: ${entry.value}'));
    });
  }
  test(
    'unrelated COCO and unvalidated proposal categories never enter guidance',
    () {
      for (final label in [
        'cat',
        'dog',
        'bottle',
        'tv',
        'TV',
        'book',
        'banana',
        'stairs',
        'door',
        'glass door',
        'pole',
        'signpost',
        'trash bin',
        'wall',
        'table',
        'vehicle',
      ]) {
        expect(ObstacleCategory.fromCoco(label), isNull);
        expect(
          coordinator
              .createObservations([detected(label)], now, 480, 720)
              .observations,
          isEmpty,
        );
      }
    },
  );
  test('vehicle priority and canonical warning remain consistent', () {
    final batch = coordinator.createObservations(
      [detected('chair'), detected('car')],
      now,
      480,
      720,
    );
    final decision = priority.selectPriority(batch.observations)!;
    expect(decision.observation.category, 'vehicle');
    expect(decision.score, 8);
    final policy = AudioGuidancePolicy();
    expect(policy.request(decision, now), 'Vehicle ahead');
    final bus = priority.selectPriority(
      coordinator
          .createObservations([detected('bus')], now, 480, 720)
          .observations,
    )!;
    expect(policy.request(bus, now), isNull);
  });
}
