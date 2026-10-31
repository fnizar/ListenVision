import 'package:flutter_test/flutter_test.dart';
import 'package:listenvision/controllers/guidance_controller.dart';
import 'package:listenvision/models/detection.dart';
import 'package:listenvision/services/audio_guidance_service.dart';
import 'package:listenvision/services/guidance_coordinator.dart';
import 'package:listenvision/services/obstacle_priority_service.dart';
import 'package:listenvision/utils/proximity_utils.dart';
import 'frontend_controller_test.dart' show TestSpeech;

Detection obstacle(String label, double x, {double confidence = 0.9}) =>
    Detection(
      className: label,
      confidence: confidence,
      x: x,
      y: 0.5,
      width: 0.1,
      height: 0.3,
    );

void main() {
  final coordinator = const GuidanceCoordinator();
  const priority = ObstaclePriorityService();
  test(
    'outside vehicle cannot mask eligible chair; original scores retained',
    () async {
      final speech = TestSpeech();
      final controller = GuidanceController(
        audio: AudioGuidanceService(engine: speech),
      );
      controller.start();
      await controller.cameraReady();
      final batch = coordinator.createObservations(
        [obstacle('car', 0.1, confidence: 0.99), obstacle('chair', 0.5)],
        DateTime.utc(2026),
        480,
        720,
      );
      final rawWinner = priority.selectPriority(batch.observations)!;
      expect(rawWinner.observation.category, 'vehicle');
      expect(rawWinner.score, 6);
      final selected = controller.acceptDecision(rawWinner, batch: batch)!;
      await pumpEventQueue();
      expect(selected.observation.category, 'chair');
      expect(selected.score, 5);
      expect(speech.warnings, ['Chair ahead']);
      expect(batch.observations, hasLength(2));
      controller.dispose();
    },
  );
  test(
    'multiple eligible candidates use existing weights and confidence tie break',
    () async {
      final controller = GuidanceController(
        audio: AudioGuidanceService(engine: TestSpeech()),
      );
      controller.start();
      await controller.cameraReady();
      final batch = coordinator.createObservations(
        [
          obstacle('chair', 0.5),
          obstacle('bicycle', 0.5),
          obstacle('person', 0.5, confidence: 0.8),
          obstacle('car', 0.5, confidence: 0.95),
        ],
        DateTime.utc(2026),
        480,
        720,
      );
      final selected = controller.acceptDecision(null, batch: batch)!;
      expect(selected.observation.detection.className, 'car');
      expect(selected.score, 8);
      controller.dispose();
    },
  );
  test('no eligible candidate yields no decision or warning', () async {
    final speech = TestSpeech();
    final controller = GuidanceController(
      audio: AudioGuidanceService(engine: speech),
    );
    controller.start();
    await controller.cameraReady();
    for (final objects in [
      <Detection>[],
      [obstacle('car', 0.1), obstacle('person', 0.9)],
    ]) {
      final batch = coordinator.createObservations(
        objects,
        DateTime.utc(2026),
        480,
        720,
      );
      expect(
        controller.acceptDecision(
          priority.selectPriority(batch.observations),
          batch: batch,
        ),
        isNull,
      );
      await pumpEventQueue();
      expect(speech.warnings, isEmpty);
    }
    controller.dispose();
  });
  test('unknown proximity remains valid across category switches', () async {
    final speech = TestSpeech();
    final controller = GuidanceController(
      audio: AudioGuidanceService(engine: speech),
    );
    controller.start();
    await controller.cameraReady();
    for (final label in ['chair', 'car']) {
      final batch = coordinator.createObservations(
        [obstacle(label, 0.5)],
        DateTime.utc(2026),
        480,
        720,
      );
      final selected = controller.acceptDecision(null, batch: batch)!;
      expect(selected.observation.proximity, ProximityLevel.unknown);
      expect(selected.observation.distanceMeters, isNull);
      expect(controller.temporalStateText, 'unknown');
      await pumpEventQueue();
    }
    expect(speech.warnings, ['Chair ahead', 'Vehicle ahead']);
    controller.dispose();
  });
  test(
    'corridor boundaries are inclusive and adjacent outside centres rejected',
    () async {
      final controller = GuidanceController(
        audio: AudioGuidanceService(engine: TestSpeech()),
      );
      controller.start();
      await controller.cameraReady();
      for (final x in [0.2999, 0.3, 0.7, 0.7001]) {
        final batch = coordinator.createObservations(
          [obstacle('chair', x)],
          DateTime.utc(2026),
          480,
          720,
        );
        final selected = controller.acceptDecision(null, batch: batch);
        expect(selected != null, x == 0.3 || x == 0.7);
        await pumpEventQueue();
      }
      controller.dispose();
    },
  );
}
