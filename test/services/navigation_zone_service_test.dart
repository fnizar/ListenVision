import 'package:flutter_test/flutter_test.dart';
import 'package:listenvision/controllers/guidance_controller.dart';
import 'package:listenvision/models/detection.dart';
import 'package:listenvision/models/obstacle_observation.dart';
import 'package:listenvision/services/audio_guidance_service.dart';
import 'package:listenvision/services/navigation_zone_service.dart';
import 'package:listenvision/services/obstacle_priority_service.dart';
import 'package:listenvision/utils/proximity_utils.dart';
import 'frontend_controller_test.dart' show TestSpeech;

ObstacleObservationBatch frame(double x) {
  final detection = Detection(
    className: 'person',
    x: x,
    y: 0.5,
    width: 0.1,
    height: 0.3,
    confidence: 0.9,
  );
  return ObstacleObservationBatch(
    observations: [
      ObstacleObservation(
        detection: detection,
        position: detection.getHorizontalPosition(1),
        distanceMeters: null,
        proximity: ProximityLevel.unknown,
        distanceStatus: DistanceStatus.uncalibrated,
      ),
    ],
    receivedAt: DateTime.utc(2026),
    uprightImageWidth: 480,
    uprightImageHeight: 720,
  );
}

void main() {
  test('middle, far left and far right use upright image geometry', () {
    final service = NavigationZoneService();
    expect(
      service.analyze(frame(0.5)).single.zone,
      NavigationZone.walkingCorridor,
    );
    expect(service.analyze(frame(0.1)).single.zone, NavigationZone.leftZone);
    expect(service.analyze(frame(0.9)).single.zone, NavigationZone.rightZone);
  });

  test('corridor boundaries inclusive and image edges remain side zones', () {
    final service = NavigationZoneService();
    for (final width in [480.0, 1280.0]) {
      expect(
        service.classify(centerPixels: width * 0.3, imageWidth: width),
        NavigationZone.walkingCorridor,
      );
      expect(
        service.classify(centerPixels: width * 0.7, imageWidth: width),
        NavigationZone.walkingCorridor,
      );
      expect(
        service.classify(centerPixels: width * 0.299, imageWidth: width),
        NavigationZone.leftZone,
      );
      expect(
        service.classify(centerPixels: width * 0.701, imageWidth: width),
        NavigationZone.rightZone,
      );
      expect(
        service.classify(centerPixels: 0, imageWidth: width),
        NavigationZone.leftZone,
      );
      expect(
        service.classify(centerPixels: width, imageWidth: width),
        NavigationZone.rightZone,
      );
    }
  });

  test('configured corridor and invalid configuration/geometry', () {
    expect(
      NavigationZoneService(
        corridorStart: 0.4,
        corridorEnd: 0.6,
      ).analyze(frame(0.35)).single.zone,
      NavigationZone.leftZone,
    );
    for (final bounds in [
      [-0.1, 0.7],
      [0.7, 0.3],
      [0.3, 1.1],
      [double.nan, 0.7],
    ]) {
      expect(
        () => NavigationZoneService(
          corridorStart: bounds[0],
          corridorEnd: bounds[1],
        ),
        throwsArgumentError,
      );
    }
    final service = NavigationZoneService();
    for (final x in [double.nan, double.infinity, -1.0, 481.0]) {
      expect(
        service.classify(centerPixels: x, imageWidth: 480),
        NavigationZone.unknown,
      );
    }
    expect(
      service.classify(centerPixels: 0, imageWidth: 0),
      NavigationZone.unknown,
    );
  });

  test('side observations retained; corridor entry raises relevance', () {
    final service = NavigationZoneService();
    final side = frame(0.1);
    final contexts = service.analyze(side);
    expect(contexts.single.observation, same(side.observations.single));
    expect(contexts.single.relevance, NavigationRelevance.low);
    expect(
      service.analyze(frame(0.5)).single.relevance,
      NavigationRelevance.high,
    );
    expect(() => contexts.clear(), throwsUnsupportedError);
    expect(
      service.analyze(
        ObstacleObservationBatch(
          observations: [],
          receivedAt: DateTime.utc(2026),
          uprightImageWidth: 480,
          uprightImageHeight: 720,
        ),
      ),
      isEmpty,
    );
  });

  test(
    'live audio suppressed on sides and eligible after corridor entry',
    () async {
      final speech = TestSpeech();
      final controller = GuidanceController(
        audio: AudioGuidanceService(engine: speech),
      );
      controller.start();
      await controller.cameraReady();
      for (final x in [0.1, 0.5]) {
        final batch = frame(x);
        final selected = const ObstaclePriorityService().selectPriority(
          batch.observations,
        );
        controller.acceptDecision(selected, batch: batch);
        await pumpEventQueue();
        expect(controller.decision, x == 0.1 ? isNull : same(selected));
        expect(selected!.score, x == 0.1 ? 6 : 8);
        expect(speech.warnings, x == 0.1 ? isEmpty : ['Person ahead']);
      }
      controller.dispose();
      await pumpEventQueue();
    },
  );
}
