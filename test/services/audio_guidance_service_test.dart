import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:listenvision/models/detection.dart';
import 'package:listenvision/models/guidance_decision.dart';
import 'package:listenvision/models/obstacle_observation.dart';
import 'package:listenvision/services/audio_guidance_service.dart';
import 'package:listenvision/utils/position_utils.dart';
import 'package:listenvision/utils/proximity_utils.dart';

GuidanceDecision warning({
  String label = 'person',
  HorizontalPosition position = HorizontalPosition.center,
  ProximityLevel proximity = ProximityLevel.nearby,
}) => GuidanceDecision(
  observation: ObstacleObservation(
    detection: Detection(
      className: label,
      confidence: 0.9,
      x: 0.5,
      y: 0.5,
      width: 0.2,
      height: 0.3,
    ),
    position: position,
    proximity: proximity,
    distanceMeters: proximity == ProximityLevel.unknown ? null : 2,
    distanceStatus: proximity == ProximityLevel.unknown
        ? DistanceStatus.uncalibrated
        : DistanceStatus.estimated,
  ),
  score: 11,
  message: 'unused placeholder',
);

class FakeSpeech implements GuidanceSpeechEngine {
  final messages = <String>[];
  int stops = 0;
  Completer<void>? initialization;
  @override
  Future<void> initialize() async {
    await initialization?.future;
  }

  @override
  Future<void> speak(String message) async {
    messages.add(message);
  }

  @override
  Future<void> stop() async {
    stops++;
  }
}

void main() {
  final start = DateTime.utc(2026);
  test('canonical categories produce navigation focused messages', () {
    final policy = AudioGuidancePolicy();
    expect(
      policy.messageFor(
        warning(
          label: 'chair',
          position: HorizontalPosition.left,
          proximity: ProximityLevel.unknown,
        ),
      ),
      'Chair left',
    );
    expect(
      policy.messageFor(
        warning(
          label: 'dining table',
          position: HorizontalPosition.right,
          proximity: ProximityLevel.far,
        ),
      ),
      'Table right, far',
    );
    expect(
      policy.messageFor(
        warning(label: 'car', proximity: ProximityLevel.veryClose),
      ),
      'Vehicle ahead, very close',
    );
    expect(
      policy.messageFor(
        warning(label: 'bicycle', position: HorizontalPosition.left),
      ),
      'Bicycle left, nearby',
    );
    expect(
      policy.messageFor(warning(label: 'stairs')),
      'Stairs ahead, nearby',
    );
    expect(policy.request(warning(label: 'banana'), start), isNull);
  });
  test(
    'concise ahead, left, right and unknown messages omit numeric distance',
    () {
      final policy = AudioGuidancePolicy();
      expect(
        policy.messageFor(warning(proximity: ProximityLevel.veryClose)),
        'Person ahead, very close',
      );
      expect(
        policy.messageFor(warning(position: HorizontalPosition.left)),
        'Person left, nearby',
      );
      expect(
        policy.messageFor(
          warning(
            label: 'chair',
            position: HorizontalPosition.right,
            proximity: ProximityLevel.far,
          ),
        ),
        'Chair right, far',
      );
      expect(
        policy.messageFor(warning(proximity: ProximityLevel.unknown)),
        'Person ahead',
      );
    },
  );
  test('identical warnings suppressed until three seconds', () {
    final policy = AudioGuidancePolicy();
    expect(policy.request(warning(), start), isNotNull);
    expect(
      policy.request(warning(), start.add(const Duration(seconds: 2))),
      isNull,
    );
    expect(
      policy.request(warning(), start.add(const Duration(seconds: 3))),
      isNotNull,
    );
  });
  test('a more urgent warning interrupts immediately', () {
    final policy = AudioGuidancePolicy();
    policy.request(warning(), start);
    expect(
      policy.request(warning(proximity: ProximityLevel.veryClose), start),
      'Person ahead, very close',
    );
    // Stairs (severity 5) outranks person (severity 1) at the same band.
    expect(
      policy.request(
        warning(label: 'stairs', proximity: ProximityLevel.veryClose),
        start,
      ),
      'Stairs ahead, very close',
    );
  });
  test(
    'switching to a different, no-more-urgent obstacle waits for the '
    'minimum gap instead of bombarding the user',
    () {
      final policy = AudioGuidancePolicy();
      policy.request(warning(), start);
      // A different object at the same or a lesser proximity band must not
      // interrupt right away: give the first warning time to be heard.
      expect(policy.request(warning(label: 'chair'), start), isNull);
      expect(
        policy.request(
          warning(label: 'chair'),
          start.add(const Duration(seconds: 1)),
        ),
        isNull,
      );
      expect(
        policy.request(
          warning(label: 'chair'),
          start.add(const Duration(seconds: 2)),
        ),
        'Chair ahead, nearby',
      );
    },
  );
  test('null produces no request or fake message', () {
    final policy = AudioGuidancePolicy();
    expect(policy.request(null, start), isNull);
    expect(policy.request(warning(), start), isNotNull);
    expect(policy.request(null, start), isNull);
    expect(policy.request(warning(), start), isNull);
  });
  test(
    'service speaks one selected warning and suppresses repeated frames',
    () async {
      final engine = FakeSpeech();
      final service = AudioGuidanceService(engine: engine, now: () => start);
      service.submit(warning());
      await pumpEventQueue();
      service.submit(warning());
      await pumpEventQueue();
      expect(engine.messages, ['Person ahead, nearby']);
      service.submit(null);
      await pumpEventQueue();
      expect(engine.messages, hasLength(1));
      await service.dispose();
    },
  );
  test('initialization retains latest decision instead of a queue', () async {
    final engine = FakeSpeech()..initialization = Completer<void>();
    final service = AudioGuidanceService(engine: engine, now: () => start);
    service.submit(warning());
    service.submit(warning(label: 'chair'));
    engine.initialization!.complete();
    await pumpEventQueue();
    expect(engine.messages, ['Chair ahead, nearby']);
    await service.dispose();
  });
  test('pause prevents pending speech; resume permits fresh warning', () async {
    final engine = FakeSpeech()..initialization = Completer<void>();
    final service = AudioGuidanceService(engine: engine, now: () => start);
    service.submit(warning());
    await service.pause();
    engine.initialization!.complete();
    await pumpEventQueue();
    expect(engine.messages, isEmpty);
    service.resume();
    service.submit(warning());
    await pumpEventQueue();
    expect(engine.messages, hasLength(1));
    await service.dispose();
    service.submit(warning(label: 'chair'));
    await pumpEventQueue();
    expect(engine.messages, hasLength(1));
  });
}
