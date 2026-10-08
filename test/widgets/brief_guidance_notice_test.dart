import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:listenvision/models/guidance_decision.dart';
import 'package:listenvision/utils/proximity_utils.dart';
import 'package:listenvision/widgets/brief_guidance_notice.dart';
import 'navigation_overlay_test.dart' show observation;

GuidanceDecision warning(ProximityLevel proximity, {double x = 0.5}) =>
    GuidanceDecision(
      observation: observation(x, proximity),
      score: 13,
      message: 'person ahead',
    );

void main() {
  testWidgets(
    'cue expires after three seconds; identical frames do not extend it',
    (tester) async {
      Future<void> show(ProximityLevel proximity) => tester.pumpWidget(
        MaterialApp(home: BriefGuidanceNotice(decision: warning(proximity))),
      );
      await show(ProximityLevel.veryClose);
      expect(find.text('Person ahead\nVery close'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await show(ProximityLevel.veryClose);
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(Text), findsNothing);
      await show(ProximityLevel.veryClose);
      expect(find.byType(Text), findsNothing);
      await show(ProximityLevel.nearby);
      expect(find.text('Person ahead\nNearby'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('unknown cue omits technical wording; null and sides hide it', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: BriefGuidanceNotice(decision: warning(ProximityLevel.unknown)),
      ),
    );
    expect(find.text('Person ahead'), findsOneWidget);
    for (final decision in [null, warning(ProximityLevel.veryClose, x: 0.1)]) {
      await tester.pumpWidget(
        MaterialApp(home: BriefGuidanceNotice(decision: decision)),
      );
      expect(find.byType(Text), findsNothing);
    }
  });
}
