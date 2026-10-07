import 'package:flutter_test/flutter_test.dart';
import 'package:listenvision/controllers/guidance_controller.dart';
import 'package:listenvision/models/detection.dart';
import 'package:listenvision/models/guidance_decision.dart';
import 'package:listenvision/models/obstacle_observation.dart';
import 'package:listenvision/services/audio_guidance_service.dart';
import 'package:listenvision/services/obstacle_priority_service.dart';
import 'package:listenvision/services/temporal_guidance_service.dart';
import 'package:listenvision/utils/position_utils.dart';
import 'package:listenvision/utils/proximity_utils.dart';
import 'frontend_controller_test.dart' show TestSpeech;

ObstacleObservation observation(
  ProximityLevel proximity, {
  String label = 'person',
  HorizontalPosition position = HorizontalPosition.center,
  double? distance,
  double confidence = 0.9,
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
  distanceMeters: proximity == ProximityLevel.unknown
      ? null
      : distance ??
            switch (proximity) {
              ProximityLevel.far => 4.0,
              ProximityLevel.nearby => 2.0,
              ProximityLevel.veryClose => 1.0,
              ProximityLevel.unknown => null,
            },
  proximity: proximity,
  distanceStatus: proximity == ProximityLevel.unknown
      ? DistanceStatus.uncalibrated
      : DistanceStatus.estimated,
);

ObstacleObservationBatch batch(List<ObstacleObservation> observations) =>
    ObstacleObservationBatch(
      observations: observations,
      receivedAt: DateTime.utc(2026),
      uprightImageWidth: 480,
      uprightImageHeight: 720,
    );

TemporalGuidanceApproval sample(
  TemporalGuidanceService service,
  ProximityLevel proximity, {
  String label = 'person',
  HorizontalPosition position = HorizontalPosition.center,
  double? distance,
}) {
  final frame = batch([
    observation(
      proximity,
      label: label,
      position: position,
      distance: distance,
    ),
  ]);
  final decision = const ObstaclePriorityService().selectPriority(
    frame.observations,
  );
  return service.evaluate(frame, decision);
}

void main() {
  test('stationary approvals retain the three-second audio cooldown', () async {
    var now = DateTime.utc(2026);
    final speech = TestSpeech();
    final controller = GuidanceController(
      audio: AudioGuidanceService(engine: speech, now: () => now),
    );
    controller.start();
    await controller.cameraReady();
    for (var i = 0; i < 4; i++) {
      final frame = batch([observation(ProximityLevel.nearby)]);
      controller.acceptDecision(
        const ObstaclePriorityService().selectPriority(frame.observations),
        batch: frame,
      );
      await pumpEventQueue();
    }
    expect(speech.warnings, ['Person ahead, nearby']);
    now = now.add(const Duration(seconds: 3));
    final frame = batch([observation(ProximityLevel.nearby)]);
    controller.acceptDecision(
      const ObstaclePriorityService().selectPriority(frame.observations),
      batch: frame,
    );
    await pumpEventQueue();
    expect(speech.warnings, ['Person ahead, nearby', 'Person ahead, nearby']);
    controller.dispose();
  });
  test('far nearby very close is approaching and allowed red risk', () {
    final service = TemporalGuidanceService();
    sample(service, ProximityLevel.far);
    sample(service, ProximityLevel.nearby);
    final result = sample(service, ProximityLevel.veryClose);
    expect(result.movement, TemporalMovement.approaching);
    expect(result.risk, RiskZone.red);
    expect(result.approvedDecision, same(result.decision));
  });
  test('very close nearby far is moving away and suppresses audio', () {
    final service = TemporalGuidanceService();
    sample(service, ProximityLevel.veryClose);
    sample(service, ProximityLevel.nearby);
    final result = sample(service, ProximityLevel.far);
    expect(result.movement, TemporalMovement.movingAway);
    expect(result.allowAudio, isFalse);
    expect(result.approvedDecision, isNull);
    expect(result.risk, RiskZone.green);
  });
  test('repeated stable obstacle remains stationary and approved', () {
    final service = TemporalGuidanceService();
    sample(service, ProximityLevel.nearby);
    sample(service, ProximityLevel.nearby);
    final result = sample(service, ProximityLevel.nearby);
    expect(result.movement, TemporalMovement.stationary);
    expect(result.allowAudio, isTrue);
  });
  test(
    'category and position changes start fresh and allow immediate warning',
    () {
      final service = TemporalGuidanceService();
      sample(service, ProximityLevel.veryClose);
      sample(service, ProximityLevel.nearby);
      sample(service, ProximityLevel.far);
      final chair = sample(service, ProximityLevel.unknown, label: 'chair');
      expect(chair.allowAudio, isTrue);
      expect(chair.movement, TemporalMovement.unknown);
      expect(chair.history, hasLength(1));
      final left = sample(
        service,
        ProximityLevel.unknown,
        label: 'chair',
        position: HorizontalPosition.left,
      );
      expect(left.history, hasLength(1));
      expect(left.allowAudio, isTrue);
    },
  );
  test('one or two samples are unknown, without delaying urgent warnings', () {
    final service = TemporalGuidanceService();
    for (var i = 0; i < 2; i++) {
      final result = sample(service, ProximityLevel.veryClose);
      expect(result.movement, TemporalMovement.unknown);
      expect(result.allowAudio, isTrue);
    }
  });
  test('risk classification includes explicit unavailable state', () {
    expect(TemporalGuidanceService.riskFor(ProximityLevel.far), RiskZone.green);
    expect(
      TemporalGuidanceService.riskFor(ProximityLevel.nearby),
      RiskZone.yellow,
    );
    expect(
      TemporalGuidanceService.riskFor(ProximityLevel.veryClose),
      RiskZone.red,
    );
    expect(
      TemporalGuidanceService.riskFor(ProximityLevel.unknown),
      RiskZone.unknown,
    );
  });
  test('unknown proximity and non-monotonic history do not claim movement', () {
    final service = TemporalGuidanceService();
    sample(service, ProximityLevel.unknown);
    sample(service, ProximityLevel.unknown);
    final unknown = sample(service, ProximityLevel.unknown);
    expect(unknown.movement, TemporalMovement.unknown);
    expect(unknown.risk, RiskZone.unknown);
    expect(unknown.allowAudio, isTrue);
    service.reset();
    sample(service, ProximityLevel.far);
    sample(service, ProximityLevel.veryClose);
    expect(
      sample(service, ProximityLevel.nearby).movement,
      TemporalMovement.unknown,
    );
  });
  test(
    'empty frame resets history; result history is immutable and bounded',
    () {
      final service = TemporalGuidanceService();
      final first = sample(service, ProximityLevel.far);
      for (var i = 0; i < 5; i++) {
        sample(service, ProximityLevel.nearby);
      }
      expect(first.history, hasLength(1));
      expect(sample(service, ProximityLevel.nearby).history, hasLength(3));
      expect(() => first.history.clear(), throwsUnsupportedError);
      expect(service.evaluate(batch([]), null).allowAudio, isFalse);
      expect(sample(service, ProximityLevel.far).history, hasLength(1));
    },
  );
  test('mismatched selection and invalid confidence are not approved', () {
    final service = TemporalGuidanceService();
    final obs = observation(ProximityLevel.nearby);
    final decision = GuidanceDecision(
      observation: obs,
      score: 11,
      message: 'person ahead',
    );
    expect(service.evaluate(batch([]), decision).allowAudio, isFalse);
    final invalid = observation(ProximityLevel.nearby, confidence: double.nan);
    expect(
      service
          .evaluate(
            batch([invalid]),
            GuidanceDecision(
              observation: invalid,
              score: 11,
              message: 'person ahead',
            ),
          )
          .allowAudio,
      isFalse,
    );
  });
  test('significant monotonic measured distance trends work within a band', () {
    final service = TemporalGuidanceService();
    sample(service, ProximityLevel.nearby, distance: 2.9);
    sample(service, ProximityLevel.nearby, distance: 2.5);
    expect(
      sample(service, ProximityLevel.nearby, distance: 2.0).movement,
      TemporalMovement.approaching,
    );
    service.reset();
    sample(service, ProximityLevel.nearby, distance: 2.0);
    sample(service, ProximityLevel.nearby, distance: 2.5);
    expect(
      sample(service, ProximityLevel.nearby, distance: 2.9).movement,
      TemporalMovement.movingAway,
    );
  });
  test(
    'live controller gates audio, keeps summary, resets on background and stop',
    () async {
      final speech = TestSpeech();
      final controller = GuidanceController(
        audio: AudioGuidanceService(
          engine: speech,
          now: () => DateTime.utc(2026),
        ),
      );
      controller.start();
      await controller.cameraReady();
      for (final proximity in [
        ProximityLevel.veryClose,
        ProximityLevel.nearby,
        ProximityLevel.far,
      ]) {
        final frame = batch([observation(proximity)]);
        final decision = const ObstaclePriorityService().selectPriority(
          frame.observations,
        );
        controller.acceptDecision(decision, batch: frame);
        await pumpEventQueue();
      }
      expect(speech.warnings, [
        'Person ahead, very close',
        'Person ahead, nearby',
      ]);
      expect(
        controller.proximityText,
        'far',
      ); // UI still shows the current decision.
      controller.setForeground(false);
      controller.setForeground(true);
      final frame = batch([observation(ProximityLevel.far)]);
      controller.acceptDecision(
        const ObstaclePriorityService().selectPriority(frame.observations),
        batch: frame,
      );
      await pumpEventQueue();
      expect(speech.warnings.last, 'Person ahead, far');
      await controller.stop();
      controller.start();
      await controller.cameraReady();
      controller.acceptDecision(
        const ObstaclePriorityService().selectPriority(frame.observations),
        batch: frame,
      );
      await pumpEventQueue();
      expect(
        speech.warnings.where((message) => message == 'Person ahead, far'),
        hasLength(2),
      );
      controller.dispose();
    },
  );
}
