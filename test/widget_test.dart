import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:listenvision/main.dart';

void main() {
  testWidgets('home has labelled, large manual and microphone controls', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(const ListenVisionApp());
    expect(find.text('ListenVision'), findsOneWidget);
    expect(find.text('State: Ready'), findsOneWidget);
    expect(find.bySemanticsLabel('System state: Ready'), findsOneWidget);
    final start = find.widgetWithText(FilledButton, 'Start Guidance');
    expect(start, findsOneWidget);
    expect(tester.getSize(start).height, greaterThanOrEqualTo(64));
    expect(
      find.widgetWithText(OutlinedButton, 'Activate voice commands'),
      findsOneWidget,
    );
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    semantics.dispose();
  });

  testWidgets('home scrolls with large text and exposes feedback settings', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 850);
    tester.view.devicePixelRatio = 1;
    tester.binding.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.binding.platformDispatcher.clearTextScaleFactorTestValue();
    });
    await tester.pumpWidget(const ListenVisionApp());
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Audio and feedback settings'));
    await tester.tap(find.text('Audio and feedback settings'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Speech enabled'));
    expect(find.text('Speech enabled'), findsOneWidget);
    expect(find.text('Haptic warning'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
