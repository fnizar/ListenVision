import 'package:flutter_test/flutter_test.dart';
import 'package:listenvision/models/detection.dart';
import 'package:listenvision/models/guidance_decision.dart';
import 'package:listenvision/models/obstacle_observation.dart';
import 'package:listenvision/services/guidance_diagnostics.dart';
import 'package:listenvision/utils/position_utils.dart';
import 'package:listenvision/utils/proximity_utils.dart';

GuidanceDecision decision({
  String label = 'person',
  HorizontalPosition position = HorizontalPosition.center,
  ProximityLevel proximity = ProximityLevel.veryClose,
}) => GuidanceDecision(
  observation: ObstacleObservation(
    detection: Detection(
      className: label,
      confidence: 0.91,
      x: 0.5,
      y: 0.5,
      width: 0.2,
      height: 0.3,
    ),
    position: position,
    distanceMeters: proximity == ProximityLevel.unknown ? null : 1.42,
    proximity: proximity,
    distanceStatus: proximity == ProximityLevel.unknown
        ? DistanceStatus.uncalibrated
        : DistanceStatus.estimated,
  ),
  score: 13,
  message: 'person ahead',
);

void main() {
  test(
    'complete cycle includes selected observation and actual audio message',
    () {
      final output = GuidanceDiagnostics().cycle(
        decision(),
        audioAction: 'request_accepted',
        audioMessage: 'Person ahead, very close',
      )!;
      for (final field in [
        'Confidence: 91%',
        'Position: ahead',
        'Distance: 1.42 m',
        'Proximity: very close',
        'Priority score: 13',
        'Selected: yes',
        'Audio message: "Person ahead, very close"',
        'Audio action: request_accepted',
      ]) {
        expect(output, contains(field));
      }
    },
  );
  test('identical suppressed frames produce no repeated cycle', () {
    final diagnostics = GuidanceDiagnostics();
    expect(
      diagnostics.cycle(decision(), audioAction: 'request_accepted'),
      isNotNull,
    );
    expect(diagnostics.cycle(decision(), audioAction: 'suppressed'), isNull);
    expect(
      diagnostics.cycle(decision(), audioAction: 'request_accepted'),
      isNotNull,
    );
  });
  test('class position and proximity changes produce diagnostics', () {
    final diagnostics = GuidanceDiagnostics();
    diagnostics.cycle(decision(), audioAction: 'request_accepted');
    expect(
      diagnostics.cycle(decision(label: 'chair'), audioAction: 'suppressed'),
      isNotNull,
    );
    expect(
      diagnostics.cycle(
        decision(position: HorizontalPosition.left),
        audioAction: 'suppressed',
      ),
      isNotNull,
    );
    expect(
      diagnostics.cycle(
        decision(proximity: ProximityLevel.unknown),
        audioAction: 'suppressed',
      ),
      contains('Distance: unknown'),
    );
  });
  test('none transition logs once without a fake message', () {
    final diagnostics = GuidanceDiagnostics();
    diagnostics.cycle(decision(), audioAction: 'request_accepted');
    expect(
      diagnostics.cycle(null, audioAction: 'suppressed'),
      contains('Selected: no'),
    );
    expect(diagnostics.cycle(null, audioAction: 'suppressed'), isNull);
  });
}
