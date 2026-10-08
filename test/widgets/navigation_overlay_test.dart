import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:listenvision/models/detection.dart';
import 'package:listenvision/models/guidance_decision.dart';
import 'package:listenvision/models/obstacle_observation.dart';
import 'package:listenvision/utils/proximity_utils.dart';
import 'package:listenvision/widgets/navigation_overlay.dart';

ObstacleObservation observation(double x, ProximityLevel proximity) {
  final detection = Detection(
    className: 'person',
    confidence: 0.9,
    x: x,
    y: 0.5,
    width: 0.2,
    height: 0.3,
  );
  return ObstacleObservation(
    detection: detection,
    position: detection.getHorizontalPosition(1),
    proximity: proximity,
    distanceMeters: proximity == ProximityLevel.unknown ? null : 1,
    distanceStatus: proximity == ProximityLevel.unknown
        ? DistanceStatus.uncalibrated
        : DistanceStatus.estimated,
  );
}

void main() {
  testWidgets('corridor guides paint without intercepting controls', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              IgnorePointer(
                child: CustomPaint(
                  painter: NavigationCorridorPainter(),
                  size: const Size(480, 720),
                ),
              ),
              const TextButton(onPressed: null, child: Text('Stop Guidance')),
            ],
          ),
        ),
      ),
    );
    expect(find.byType(CustomPaint), findsWidgets);
    expect(find.text('Stop Guidance'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  test('corridor observation colors reuse existing risk classification', () {
    expect(
      NavigationOverlayStyle.colorFor(observation(0.5, ProximityLevel.far)),
      Colors.greenAccent,
    );
    expect(
      NavigationOverlayStyle.colorFor(observation(0.5, ProximityLevel.nearby)),
      Colors.yellowAccent,
    );
    expect(
      NavigationOverlayStyle.colorFor(
        observation(0.5, ProximityLevel.veryClose),
      ),
      Colors.redAccent,
    );
    expect(
      NavigationOverlayStyle.colorFor(observation(0.5, ProximityLevel.unknown)),
      Colors.white,
    );
    for (final x in [0.1, 0.9]) {
      final side = observation(x, ProximityLevel.veryClose);
      expect(NavigationOverlayStyle.highlights(side), isFalse);
      expect(NavigationOverlayStyle.colorFor(side), Colors.white54);
    }
    expect(NavigationOverlayStyle.highlights(null), isFalse);
  });
  test('corridor boundaries reuse the navigation service', () {
    for (final x in [0.3, 0.7]) {
      expect(
        NavigationOverlayStyle.highlights(
          observation(x, ProximityLevel.nearby),
        ),
        isTrue,
      );
    }
  });
  testWidgets(
    'banner describes corridor obstacle and hides side/no decisions',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          home: NavigationWarningBanner(
            decision: GuidanceDecision(
              observation: observation(0.5, ProximityLevel.veryClose),
              score: 13,
              message: 'person ahead',
            ),
          ),
        ),
      );
      expect(find.text('Person ahead - Very close'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Person ahead - Very close'),
        findsOneWidget,
      );
      for (final decision in [
        null,
        GuidanceDecision(
          observation: observation(0.1, ProximityLevel.veryClose),
          score: 11,
          message: 'person left',
        ),
      ]) {
        await tester.pumpWidget(
          MaterialApp(home: NavigationWarningBanner(decision: decision)),
        );
        expect(find.byType(Text), findsNothing);
      }
      semantics.dispose();
    },
  );
}
