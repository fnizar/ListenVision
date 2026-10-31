import 'dart:async';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

import '../models/detector_model.dart';
import '../models/detection.dart';
import '../models/distance_calibration.dart';
import '../models/guidance_decision.dart';
import '../controllers/guidance_controller.dart';

import '../models/obstacle_observation.dart';
import '../services/guidance_coordinator.dart';
import '../services/guidance_diagnostics.dart';
import '../utils/position_utils.dart';
import '../utils/proximity_utils.dart';
import '../widgets/navigation_overlay.dart';
import '../services/detector_worker.dart';

class CameraScreen extends StatefulWidget {
  final GuidanceController controller;
  final bool debugDiagnostics;
  const CameraScreen({
    super.key,
    required this.controller,
    this.debugDiagnostics = false,
  });
  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen>
    with WidgetsBindingObserver {
  CameraController? _camera;
  Interpreter? _model;
  String _executor = 'unknown';
  DetectorWorker? _detector;
  Future<void>? _pending;
  late final Future<void> _initialization;
  bool _busy = false;
  bool _closed = false;
  bool _paused = false;
  String? _error;
  List<Detection> _boxes = [];
  final _guidanceCoordinator = GuidanceCoordinator(
    calibration: DistanceCalibration.samsungDefault,
  );
  // Latest frame interpretation, ready for future guidance consumers.
  ObstacleObservationBatch? observationBatch;
  late final _guidanceDiagnostics = widget.controller.diagnostics;
  GuidanceDecision? guidanceDecision;
  GuidanceDecision? _lastLoggedDecision;
  bool _hasLoggedDecision = false;
  String? _lastObservationSummary;
  List<Detection> _lastMeasurementDetections = [];
  DateTime? _lastMeasurementLogAt;
  int? _lastMeasurementWidth;
  int? _lastMeasurementHeight;
  double? _imageRatio;
  int? _displayFrameId;

  // Safety monitoring: a blind user cannot see that the camera stalled or
  // that the scene is too dark, so both are spoken.
  static const _lowLightLuma = 35.0;
  static const _stallTimeout = Duration(seconds: 5);
  Timer? _watchdog;
  DateTime? _lastFrameDoneAt;
  bool _stallAnnounced = false;
  int _darkFrames = 0;
  DateTime? _lastLowLightAlertAt;

  void _checkLight(Object? luma) {
    if (luma is! double) return;
    _darkFrames = luma < _lowLightLuma ? _darkFrames + 1 : 0;
    final now = DateTime.now();
    if (_darkFrames >= 3 &&
        (_lastLowLightAlertAt == null ||
            now.difference(_lastLowLightAlertAt!) >
                const Duration(seconds: 30))) {
      _lastLowLightAlertAt = now;
      unawaited(
        widget.controller.announceGuidanceAlert(
          'Low light. Obstacle detection may be unreliable.',
        ),
      );
    }
  }

  void _startWatchdog() {
    _lastFrameDoneAt = DateTime.now();
    _watchdog?.cancel();
    _watchdog = Timer.periodic(const Duration(seconds: 1), (_) {
      final last = _lastFrameDoneAt;
      if (_closed || _paused || _error != null || last == null) return;
      if (!_stallAnnounced && DateTime.now().difference(last) > _stallTimeout) {
        _stallAnnounced = true;
        unawaited(
          widget.controller.announceGuidanceAlert(
            'Warning. Guidance interrupted. Camera is not responding.',
          ),
        );
      }
    });
  }

  void _frameCompleted() {
    _lastFrameDoneAt = DateTime.now();
    if (_stallAnnounced) {
      _stallAnnounced = false;
      unawaited(widget.controller.announceGuidanceAlert('Guidance resumed.'));
    }
  }

  @override
  void initState() {
    super.initState();
    widget.controller.cameraMounted();
    WidgetsBinding.instance.addObserver(this);
    _initialization = _initialize();
  }

  Future<void> _initialize() async {
    try {
      // Try the NNAPI accelerator first. Some devices reject operators in
      // newer exports (the Samsung Note 20 rejects the YOLOE graph), and
      // tflite_flutter then fails outright, so fall back to the CPU.
      var executor = 'nnapi';
      Interpreter model;
      try {
        model = await Interpreter.fromAsset(
          DetectorModel.active.asset,
          options: InterpreterOptions()
            ..threads = 2
            ..useNnApiForAndroid = true,
        );
      } catch (error) {
        debugPrint('ListenVisionExecution nnapi_failed: $error');
        executor = 'cpu';
        model = await Interpreter.fromAsset(
          DetectorModel.active.asset,
          options: InterpreterOptions()..threads = 4,
        );
      }
      _executor = executor;
      _model = model;
      if (_closed) return;
      final input = model.getInputTensor(0);
      final output = model.getOutputTensor(0);
      if (!listEquals(input.shape, DetectorModel.active.inputShape) ||
          !listEquals(output.shape, DetectorModel.active.outputShape) ||
          input.type != TensorType.float32 ||
          output.type != TensorType.float32) {
        throw StateError(
          'Unexpected model tensors: ${input.shape}, ${output.shape}',
        );
      }
      _detector = await DetectorWorker.start(model.address);
      if (_closed) return;
      debugPrint(
        'ListenVisionExecution model=${DetectorModel.active.id} '
        'executor=$_executor threads=${_executor == 'cpu' ? 4 : 2} '
        '(NNAPI may still run part of the graph on CPU; not observable)',
      );
      final cameras = await availableCameras();
      if (_closed) return;
      if (cameras.isEmpty) throw StateError('No camera available.');
      final rear = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final camera = CameraController(
        rear,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );
      _camera = camera;
      await camera.initialize();
      if (_closed) return;
      await camera.lockCaptureOrientation(DeviceOrientation.portraitUp);
      if (_closed) return;
      if (mounted) setState(() {});
      await camera.startImageStream((frame) {
        final trace = _guidanceDiagnostics.receiveFrame(
          droppedReason: _busy
              ? 'busy'
              : _closed || _paused || _error != null
              ? 'inactive'
              : null,
        );
        if (trace == null) return;
        _pending = _detect(frame, trace);
      });
      _startWatchdog();
      unawaited(widget.controller.cameraReady());
    } catch (e, stack) {
      debugPrint('ListenVision initialization: $e\n$stack');
      if (mounted) {
        setState(() => _error = e.toString());
        widget.controller.reportCameraError();
      }
    }
  }

  Future<void> _detect(CameraImage frame, GuidanceFrameTrace trace) async {
    final receivedAt = DateTime.now();
    _busy = true;
    try {
      if (frame.format.group != ImageFormatGroup.yuv420) {
        throw StateError('Unexpected camera format: ${frame.format.group}');
      }
      final description = _camera!.description;
      if (description.lensDirection != CameraLensDirection.back) {
        throw StateError('This diagnostic version requires the rear camera.');
      }
      final request = <String, Object>{
        'width': frame.width,
        'height': frame.height,
        'rotation': description.sensorOrientation,
        'planes': frame.planes
            .map(
              (plane) => <String, Object>{
                'bytes': plane.bytes,
                'row': plane.bytesPerRow,
                'pixel': plane.bytesPerPixel ?? 1,
              },
            )
            .toList(),
      };
      final dispatch = Stopwatch()..start();
      final result = await _detector!.detect(request);
      trace.workerRoundtripUs = dispatch.elapsedMicroseconds;
      if (!mounted || _closed || _paused) {
        _guidanceDiagnostics.finishFrame(trace, discarded: true);
        return;
      }
      _frameCompleted();
      _checkLight(result['meanLuminance']);
      trace.preprocessingUs = result['prepareUs'] as int;
      trace.tensorPackingUs = result['packingUs'] as int;
      trace.inferenceCallUs = result['inferenceUs'] as int;
      trace.outputReadUs = result['outputReadUs'] as int;
      trace.workerTotalUs = result['workerTotalUs'] as int;
      trace.postprocessingUs = result['postUs'] as int;
      final guidanceStarted = _guidanceDiagnostics.nowUs;
      final boxes = (result['boxes'] as List).cast<Map<String, Object>>();
      // Create reusable objects only after NMS, so suppressed duplicate
      // candidates cannot reach future guidance consumers.
      final detections = boxes.map((box) {
        final corners = box['box'] as List<double>;
        // These corners already describe the upright image in [0, 1]. Keep
        // that normalisation so geometry is independent of preview resolution.
        return Detection(
          className: DetectorModel.active.labels[box['classId'] as int],
          confidence: box['score'] as double,
          x: (corners[0] + corners[2]) / 2,
          y: (corners[1] + corners[3]) / 2,
          width: corners[2] - corners[0],
          height: corners[3] - corners[1],
        );
      }).toList();
      // Match the worker's upright-image dimensions without changing its
      // preprocessing or using preview/model dimensions for frame context.
      final swapped =
          description.sensorOrientation == 90 ||
          description.sensorOrientation == 270;
      final batch = _guidanceCoordinator.createObservations(
        detections,
        receivedAt,
        swapped ? frame.height : frame.width,
        swapped ? frame.width : frame.height,
      );
      trace.detectionCount = detections.length;
      final decision = widget.controller.acceptDecision(
        null,
        batch: batch,
        frame: trace,
        guidanceStartedUs: guidanceStarted,
      );
      if (kDebugMode && decision == null) {
        _guidanceDiagnostics.report(
          null,
          audioAction: 'suppressed',
          reason: trace.suppressionReason,
          frameId: trace.frameId,
        );
      }
      if (kDebugMode) {
        _logGuidanceDecision(decision);
        _logCalibrationMeasurements(batch);
        // Stable ordering prevents confidence-order changes from repeating
        // the same summary. Keep duplicate rows to reflect observation counts.
        final rows =
            batch.observations
                .map(
                  (observation) =>
                      '- ${observation.category} / '
                      '${PositionUtils.toReadableText(observation.position)} / '
                      '${ProximityUtils.toReadableText(observation.proximity)} / '
                      '${observation.distanceStatus.name}',
                )
                .toList()
              ..sort();
        final summary = rows.isEmpty
            ? 'Observations: none'
            : 'Observations:\n${rows.join('\n')}';
        if (summary != _lastObservationSummary) {
          _lastObservationSummary = summary;
          debugPrint(summary);
        }
      }
      setState(() {
        _boxes = detections;
        _displayFrameId = trace.frameId;
        observationBatch = batch;
        guidanceDecision = decision;
        _imageRatio = result['ratio'] as double;
      });
      _guidanceDiagnostics.finishFrame(trace);
    } catch (e, stack) {
      _guidanceDiagnostics.finishFrame(trace, error: 'processing_failed');
      debugPrint('ListenVision detection: $e\n$stack');
      if (mounted && !_closed) {
        setState(() => _error = e.toString());
        widget.controller.reportCameraError();
      }
    } finally {
      _busy = false;
    }
  }

  /// Compare semantic selection and coarse geometry, not frame object identity.
  void _logGuidanceDecision(GuidanceDecision? decision) {
    if (!kDebugMode) return;
    final previous = _lastLoggedDecision;
    var changed =
        !_hasLoggedDecision || (decision == null) != (previous == null);
    if (decision != null && previous != null) {
      final current = decision.observation;
      final old = previous.observation;
      final distance = current.distanceMeters;
      final oldDistance = old.distanceMeters;
      changed =
          changed ||
          decision.score != previous.score ||
          current.category != old.category ||
          current.position != old.position ||
          current.proximity != old.proximity ||
          current.distanceStatus != old.distanceStatus ||
          (current.detection.x - old.detection.x).abs() >= 0.1 ||
          (current.detection.y - old.detection.y).abs() >= 0.1 ||
          (distance == null) != (oldDistance == null) ||
          (distance != null &&
              oldDistance != null &&
              (distance - oldDistance).abs() >=
                  math.max(0.2, oldDistance * 0.1));
    }
    if (!changed) return;
    _lastLoggedDecision = decision;
    _hasLoggedDecision = true;
    if (decision == null) {
      debugPrint('Guidance Decision: none');
      return;
    }
    final observation = decision.observation;
    debugPrint(
      'Guidance Decision:\n'
      'Object: ${observation.category}\n'
      'Position: ${PositionUtils.toReadableText(observation.position)}\n'
      'Distance: ${observation.distanceMeters == null ? 'unknown' : '${observation.distanceMeters!.toStringAsFixed(1)} m'}\n'
      'Proximity: ${ProximityUtils.toReadableText(observation.proximity)}\n'
      'Priority score: ${decision.score}\n'
      'Message: ${decision.message}',
    );
  }

  /// Logs restored upright-image measurements, never model/preview pixels.
  /// This logging supports empirical calibration by collecting bounding box
  /// measurements from the actual smartphone camera stream.
  void _logCalibrationMeasurements(ObstacleObservationBatch batch) {
    if (!kDebugMode) return;
    final imageWidth = batch.uprightImageWidth;
    final imageHeight = batch.uprightImageHeight;
    final detections = batch.observations.map((o) => o.detection);
    final now = DateTime.now();
    final previousTime = _lastMeasurementLogAt;
    if (previousTime != null &&
        now.difference(previousTime) < const Duration(seconds: 1)) {
      return;
    }

    final valid =
        detections
            .where(
              (detection) =>
                  detection.className.isNotEmpty &&
                  detection.confidence.isFinite &&
                  detection.confidence >= 0 &&
                  detection.confidence <= 1 &&
                  [
                    detection.x,
                    detection.y,
                    detection.width,
                    detection.height,
                  ].every(
                    (value) => value.isFinite && value >= 0 && value <= 1,
                  ) &&
                  detection.width > 0 &&
                  detection.height > 0,
            )
            .toList()
          ..sort((a, b) {
            final labelOrder = a.className.compareTo(b.className);
            if (labelOrder != 0) return labelOrder;
            final heightOrder = a.height.compareTo(b.height);
            return heightOrder != 0 ? heightOrder : a.width.compareTo(b.width);
          });
    // Compare against the last logged sample so gradual changes accumulate.
    // Ignore confidence jitter; require the larger of 5% and 5 px.
    // Repeat stable samples after five seconds, subject to frame availability.
    var changed =
        imageWidth != _lastMeasurementWidth ||
        imageHeight != _lastMeasurementHeight ||
        valid.length != _lastMeasurementDetections.length;
    if (!changed) {
      for (var i = 0; i < valid.length; i++) {
        final current = valid[i];
        final previous = _lastMeasurementDetections[i];
        if (current.className != previous.className ||
            (current.height - previous.height).abs() * imageHeight >=
                math.max(5.0, previous.height * imageHeight * 0.05) ||
            (current.width - previous.width).abs() * imageWidth >=
                math.max(5.0, previous.width * imageWidth * 0.05)) {
          changed = true;
          break;
        }
      }
    }
    final cooldownElapsed =
        previousTime == null ||
        now.difference(previousTime) >= const Duration(seconds: 5);
    if (!changed && !cooldownElapsed) return;
    _lastMeasurementDetections = valid;
    _lastMeasurementWidth = imageWidth;
    _lastMeasurementHeight = imageHeight;
    _lastMeasurementLogAt = now;
    for (final detection in valid) {
      final observation = batch.observations.firstWhere(
        (observation) => identical(observation.detection, detection),
      );
      debugPrint(
        'Calibration Sample:\n'
        'Object: ${detection.className}\n'
        'Confidence: ${(detection.confidence * 100).round()}%\n'
        'Bounding box height: ${(detection.height * imageHeight).round()} px\n'
        'Bounding box width: ${(detection.width * imageWidth).round()} px\n'
        'Image height: $imageHeight px\n'
        'Image width: $imageWidth px\n'
        'Estimated distance: ${observation.distanceMeters == null ? 'unknown' : '${observation.distanceMeters!.toStringAsFixed(2)} metres'}\n'
        'Proximity: ${ProximityUtils.toReadableText(observation.proximity)}\n'
        'Status: ${observation.distanceStatus.name}',
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _paused = state != AppLifecycleState.resumed;
    // Restart the stall clock so returning to the app is not reported as a stall.
    if (!_paused) _lastFrameDoneAt = DateTime.now();
    widget.controller.setForeground(!_paused);
    if (_paused && mounted) {
      setState(() {
        _boxes = [];
        observationBatch = null;
        guidanceDecision = null;
        _lastLoggedDecision = null;
        _hasLoggedDecision = false;
      });
    }
  }

  @override
  void dispose() {
    _closed = true;
    _watchdog?.cancel();

    WidgetsBinding.instance.removeObserver(this);
    unawaited(
      _release()
          .catchError((Object error) {
            debugPrint('Camera release: $error');
          })
          .whenComplete(widget.controller.cameraReleased),
    );
    super.dispose();
  }

  Future<void> _release() async {
    await _initialization;
    try {
      if (_camera?.value.isStreamingImages ?? false) {
        await _camera!.stopImageStream();
      }
    } finally {
      await _pending;
      // Stop/restart must release both resources, even if stopping the stream
      // fails. Closing the model still waits for the existing worker to finish.
      try {
        await _camera?.dispose();
      } finally {
        try {
          await _detector?.close();
        } finally {
          _model?.close();
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final camera = _camera;
    return Semantics(
      label: 'Live rear camera preview',
      child: ExcludeSemantics(
        child: _error != null
            ? const Center(
                child: Text(
                  'Camera unavailable. Use Stop Guidance to restart.',
                ),
              )
            : camera == null || !camera.value.isInitialized
            ? const Center(child: CircularProgressIndicator())
            : ClipRect(
                child: SizedBox.expand(
                  child: FittedBox(
                    fit: BoxFit.cover,
                    child: SizedBox(
                      width:
                          1000 * (_imageRatio ?? 1 / camera.value.aspectRatio),
                      height: 1000,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          CameraPreview(camera),
                          // Presentation only: inference and observations continue
                          // in normal mode even though technical paint is hidden.
                          if (widget.debugDiagnostics)
                            IgnorePointer(
                              child: CustomPaint(
                                painter: _BoxPainter(
                                  _boxes,
                                  widget.debugDiagnostics,
                                  observationBatch?.observations ?? const [],
                                  frameId: _displayFrameId,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

class _BoxPainter extends CustomPainter {
  final List<Detection> boxes;
  final bool debugDiagnostics;
  final List<ObstacleObservation> observations;
  final int? frameId;
  _BoxPainter(
    this.boxes,
    this.debugDiagnostics,
    this.observations, {
    this.frameId,
  });

  @override
  void paint(Canvas canvas, Size size) {
    NavigationCorridorPainter().paint(canvas, size);
    final byDetection = {
      for (final observation in observations)
        observation.detection: observation,
    };
    final paint = Paint()
      ..color = Colors.greenAccent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    for (final detection in boxes) {
      final color = NavigationOverlayStyle.colorFor(byDetection[detection]);
      paint.color = color;
      final rect = Rect.fromCenter(
        center: Offset(detection.x * size.width, detection.y * size.height),
        width: detection.width * size.width,
        height: detection.height * size.height,
      );
      canvas.drawRect(rect, paint);
      final label =
          '${detection.className} '
          '${debugDiagnostics ? '${(detection.confidence * 100).round()}% [frame ${frameId ?? '?'}]' : ''}';
      final text = TextPainter(
        text: TextSpan(
          text: label,
          style: const TextStyle(
            color: Colors.black,
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: size.width);
      final x = rect.left
          .clamp(0.0, math.max(0.0, size.width - text.width - 8))
          .toDouble();
      final y = math.max(0.0, rect.top - text.height - 8);
      canvas.drawRect(
        Rect.fromLTWH(x, y, text.width + 8, text.height + 8),
        Paint()..color = color,
      );
      text.paint(canvas, Offset(x + 4, y + 4));
    }
  }

  @override
  bool shouldRepaint(covariant _BoxPainter oldDelegate) =>
      oldDelegate.boxes != boxes ||
      oldDelegate.observations != observations ||
      oldDelegate.debugDiagnostics != debugDiagnostics ||
      oldDelegate.frameId != frameId;
}
