import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:listenvision/controllers/guidance_controller.dart';
import 'package:listenvision/models/detection.dart';
import 'package:listenvision/models/distance_calibration.dart';
import 'package:listenvision/models/guidance_decision.dart';
import 'package:listenvision/models/live_camera_health.dart';
import 'package:listenvision/models/obstacle_observation.dart';
import 'package:listenvision/screens/live_guidance_screen.dart';
import 'package:listenvision/services/audio_guidance_service.dart';
import 'package:listenvision/services/guidance_diagnostics.dart';
import 'package:listenvision/theme/listenvision_theme.dart';
import 'package:listenvision/utils/position_utils.dart';
import 'package:listenvision/utils/proximity_utils.dart';
import 'package:listenvision/widgets/developer_readout.dart';
import 'package:listenvision/widgets/reversing_camera_overlay.dart';

import '../services/frontend_controller_test.dart' show TestSpeech;

final _chair = Detection(
  className: 'chair',
  confidence: .84,
  x: .5,
  y: .65,
  width: .2,
  height: .3,
);

ObstacleObservation _obstacle({double? metres, bool upper = false}) =>
    ObstacleObservation(
      detection: _chair,
      position: HorizontalPosition.center,
      distanceMeters: metres,
      distanceStatus: metres == null
          ? DistanceStatus.uncalibrated
          : DistanceStatus.estimated,
      proximity: metres == null
          ? ProximityLevel.unknown
          : ProximityLevel.nearby,
      distanceMethod: metres == null
          ? DistanceMethod.none
          : DistanceMethod.groundContact,
      distanceIsUpperBound: upper,
    );

GuidanceDecision _selection(ObstacleObservation observation) =>
    GuidanceDecision(
      observation: observation,
      score: 2,
      message: 'chair ahead',
    );

void main() {
  testWidgets(
    'preview, box and calibrated corridor share a fitted image rect',
    (tester) async {
      ReversingCameraPainter? painter;
      const previewKey = ValueKey('camera-texture-fixture');
      final fixture = _obstacle(metres: 2.4, upper: true);
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 350,
              height: 260,
              child: CameraViewport(
                preview: const ColoredBox(key: previewKey, color: Colors.black),
                imageAspectRatio: 2 / 3,
                overlay: (imageRect) => painter = ReversingCameraPainter(
                  imageRect: imageRect,
                  boxes: [_chair],
                  observations: [fixture],
                  selected: fixture,
                  calibration: DistanceCalibration.samsungDefault,
                  imageHeightPixels: 720,
                  showGuides: true,
                ),
              ),
            ),
          ),
        ),
      );
      final fit = CameraViewport.fit(const Size(350, 260), 2 / 3);
      expect(painter!.imageRect, fit);
      expect(tester.getSize(find.byKey(previewKey)), fit.size);
      expect(
        painter!.project(.3, 0).dx,
        closeTo(fit.left + fit.width * .3, .0001),
      );
      expect(
        painter!.project(.7, 0).dx,
        closeTo(fit.left + fit.width * .7, .0001),
      );
      expect(painter!.boxRect(_chair).center, painter!.project(.5, .65));
      for (final distance in [1.5, 3.0, 5.0]) {
        final row = .5 + 1.2 * 204 / distance / 720;
        expect(painter!.groundRow(distance), closeTo(row, .0001));
        expect(
          painter!.project(.3, row).dy,
          closeTo(fit.top + row * fit.height, .0001),
        );
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'normal view shows only current guidance and retains Stop across health changes',
    (tester) async {
      final controller = GuidanceController(
        audio: AudioGuidanceService(engine: TestSpeech()),
      );
      late ValueChanged<LiveCameraHealth> health;
      var stopped = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: ListenVisionTheme.build(),
          home: LiveGuidanceScreen(
            controller: controller,
            developer: false,
            preview: (report) {
              health = report;
              return const ColoredBox(color: Colors.black);
            },
            onStop: () => stopped = true,
            onVoice: () {},
          ),
        ),
      );
      expect(find.text('Starting guidance'), findsOneWidget);
      expect(find.text('Waiting for current guidance.'), findsOneWidget);
      expect(find.byType(DeveloperReadout), findsNothing);
      expect(find.byTooltip('Activate voice commands'), findsOneWidget);

      controller.decision = _selection(_obstacle());
      health(LiveCameraHealth.active);
      await tester.pumpAndSettle();
      expect(find.text('Chair ahead'), findsOneWidget);
      expect(find.text('Proximity unavailable'), findsOneWidget);

      health(LiveCameraHealth.lowLight);
      await tester.pumpAndSettle();
      expect(find.text('Low light'), findsOneWidget);

      health(LiveCameraHealth.interrupted);
      await tester.pumpAndSettle();
      expect(find.text('Guidance interrupted'), findsOneWidget);
      expect(find.text('Chair ahead'), findsNothing);

      health(LiveCameraHealth.unavailable);
      await tester.pumpAndSettle();
      expect(find.text('Camera unavailable'), findsOneWidget);
      await tester.tap(find.text('Stop Guidance').hitTestable());
      expect(stopped, isTrue);

      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );

  testWidgets(
    'developer metrics use measured fields and stop stays accessible with expanded details',
    (tester) async {
      tester.view.physicalSize = const Size(350, 610);
      tester.view.devicePixelRatio = 1;
      tester.binding.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        tester.binding.platformDispatcher.clearTextScaleFactorTestValue();
      });
      final controller = GuidanceController(
        audio: AudioGuidanceService(engine: TestSpeech()),
      );
      final diagnostics = controller.diagnostics;
      diagnostics.resetSession();
      diagnostics.modelId = 'yolov8n-coco';
      diagnostics.executor = 'nnapi';
      diagnostics.meanLuminance = 82;
      diagnostics.framesPerSecond = 3.4;
      diagnostics.receiveFrame(droppedReason: 'busy');
      final frame = diagnostics.receiveFrame()!
        ..inferenceCallUs = 121000
        ..detectionCount = 1
        ..decision = _selection(_obstacle(metres: 2.4, upper: true));
      diagnostics.finishFrame(frame);
      frame.audio('request_accepted', reason: 'none');
      diagnostics.platformEvent('speech_started');
      late ValueChanged<LiveCameraHealth> health;
      var stopped = false;
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          theme: ListenVisionTheme.build(),
          home: LiveGuidanceScreen(
            controller: controller,
            developer: true,
            preview: (report) {
              health = report;
              return const ColoredBox(color: Colors.black);
            },
            onStop: () => stopped = true,
            onVoice: () {},
          ),
        ),
      );
      health(LiveCameraHealth.active);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Inference, 121 ms'), findsOneWidget);
      expect(find.bySemanticsLabel('Dropped frames, 50%'), findsOneWidget);
      expect(find.textContaining('NNAPI requested'), findsOneWidget);
      await tester.tap(find.text('Show diagnostics'));
      await tester.pumpAndSettle();
      expect(find.byType(DeveloperDetails), findsOneWidget);
      expect(find.textContaining('Estimated at most 2.4 m'), findsOneWidget);
      expect(find.textContaining('Upper bound  Yes'), findsOneWidget);
      expect(find.textContaining('Accepted by TTS'), findsOneWidget);
      expect(
        find.textContaining('Audible playback  Unverified'),
        findsOneWidget,
      );
      expect(find.text('Stop Guidance').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);

      health(LiveCameraHealth.paused);
      await tester.pumpAndSettle();
      expect(find.textContaining('Estimated at most 2.4 m'), findsNothing);
      expect(find.bySemanticsLabel('Inference, Unavailable'), findsOneWidget);
      expect(find.textContaining('Received  2'), findsOneWidget);

      await tester.tap(find.text('Stop Guidance').hitTestable());
      expect(stopped, isTrue);
      await tester.pumpWidget(const SizedBox());
      semantics.dispose();
      controller.dispose();
    },
  );

  test('new sessions clear stale model, luminance, FPS and frame values', () {
    final diagnostics = GuidanceDiagnostics();
    diagnostics.modelId = 'yoloe-11s-listenvision-320';
    diagnostics.executor = 'cpu';
    diagnostics.meanLuminance = 22;
    diagnostics.finishFrame(diagnostics.receiveFrame()!);
    diagnostics.framesPerSecond = 2.5;
    diagnostics.resetSession();
    expect(diagnostics.modelId, 'unknown');
    expect(diagnostics.executor, 'unknown');
    expect(diagnostics.meanLuminance, isNull);
    expect(diagnostics.framesPerSecond, isNull);
    expect(diagnostics.latestFrame, isNull);
    expect(diagnostics.receivedFrames, 0);
    diagnostics.dispose();
  });
}
