import 'dart:async';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

import '../models/coco_labels.dart';
import '../models/detection.dart';
import '../models/distance_calibration.dart';
import '../models/guidance_decision.dart';
import '../services/obstacle_priority_service.dart';
import '../controllers/guidance_controller.dart';

import '../models/obstacle_observation.dart';
import '../services/guidance_coordinator.dart';
import '../utils/position_utils.dart';
import '../utils/proximity_utils.dart';
import '../widgets/navigation_overlay.dart';

// Portrait Android YUV420 frames are sampled directly into a letterboxed RGB
// tensor. Only one frame is processed at a time; incoming frames are dropped
// while busy so detections cannot build up in a stale queue.
Map<String, Object> detectFrame(Map<String, Object> request) {
  final prepareWatch = Stopwatch()..start();
  final rawWidth = request['width'] as int;
  final rawHeight = request['height'] as int;
  final rotation = request['rotation'] as int;
  final planes = (request['planes'] as List).cast<Map<String, Object>>();
  if (planes.length != 3) {
    throw StateError('Expected three YUV420 planes, got ${planes.length}.');
  }
  final yBytes = planes[0]['bytes'] as Uint8List;
  final uBytes = planes[1]['bytes'] as Uint8List;
  final vBytes = planes[2]['bytes'] as Uint8List;
  final yStride = planes[0]['row'] as int;
  final uStride = planes[1]['row'] as int;
  final vStride = planes[2]['row'] as int;
  final yStep = planes[0]['pixel'] as int;
  final uStep = planes[1]['pixel'] as int;
  final vStep = planes[2]['pixel'] as int;
  final swapped = rotation == 90 || rotation == 270;
  final sourceWidth = swapped ? rawHeight : rawWidth;
  final sourceHeight = swapped ? rawWidth : rawHeight;
  const edge = 640;
  final scale = math.min(edge / sourceWidth, edge / sourceHeight);
  final resizedWidth = (sourceWidth * scale).round();
  final resizedHeight = (sourceHeight * scale).round();
  final left = (edge - resizedWidth) ~/ 2;
  final top = (edge - resizedHeight) ~/ 2;
  final input = Float32List(edge * edge * 3);
  input.fillRange(0, input.length, 114 / 255);
  for (var y = 0; y < resizedHeight; y++) {
    final sy = ((y + 0.5) * sourceHeight / resizedHeight).floor()
        .clamp(0, sourceHeight - 1).toInt();
    for (var x = 0; x < resizedWidth; x++) {
      final sx = ((x + 0.5) * sourceWidth / resizedWidth).floor()
          .clamp(0, sourceWidth - 1).toInt();
      late final int rx;
      late final int ry;
      switch (rotation) {
        case 90:
          rx = sy;
          ry = rawHeight - 1 - sx;
          break;
        case 180:
          rx = rawWidth - 1 - sx;
          ry = rawHeight - 1 - sy;
          break;
        case 270:
          rx = rawWidth - 1 - sy;
          ry = sx;
          break;
        default:
          rx = sx;
          ry = sy;
      }
      final luminance = yBytes[ry * yStride + rx * yStep].toDouble();
      final u = uBytes[(ry ~/ 2) * uStride + (rx ~/ 2) * uStep] - 128.0;
      final v = vBytes[(ry ~/ 2) * vStride + (rx ~/ 2) * vStep] - 128.0;
      final offset = ((y + top) * edge + x + left) * 3;
      input[offset] = (luminance + 1.402 * v).clamp(0.0, 255.0) / 255;
      input[offset + 1] = (luminance - 0.344136 * u - 0.714136 * v)
          .clamp(0.0, 255.0) / 255;
      input[offset + 2] = (luminance + 1.772 * u).clamp(0.0, 255.0) / 255;
    }
  }
  final prepareMs = prepareWatch.elapsedMilliseconds;
  // Parent owns and closes the interpreter after this worker finishes.
  final interpreter = Interpreter.fromAddress(
      request['address'] as int, allocated: true);
  final output = [List.generate(84, (_) => List<double>.filled(8400, 0))];
  final inferenceWatch = Stopwatch()..start();
  interpreter.run(input.reshape([1, edge, edge, 3]), output);
  final inferenceMs = inferenceWatch.elapsedMilliseconds;
  final rows = output[0];
  final candidates = <Map<String, Object>>[];
  for (var i = 0; i < 8400; i++) {
    var confidence = 0.0;
    var classId = 0;
    for (var c = 0; c < 80; c++) {
      if (rows[c + 4][i] > confidence) {
        confidence = rows[c + 4][i];
        classId = c;
      }
    }
    if (confidence < 0.60) continue;

const allowedLabels = {
  'person',
  'chair',
  'dining table',
  'car',
  'motorcycle',
  'bus',
  'truck',
  'bicycle',
};

if (!allowedLabels.contains(cocoLabels[classId])) continue;
    // Ultralytics TFLite exports use coordinates normalized to model input.
    final cx = rows[0][i] * edge;
    final cy = rows[1][i] * edge;
    final width = rows[2][i] * edge;
    final height = rows[3][i] * edge;
    final x1 = ((cx - width / 2 - left) / resizedWidth).clamp(0.0, 1.0).toDouble();
    final y1 = ((cy - height / 2 - top) / resizedHeight).clamp(0.0, 1.0).toDouble();
    final x2 = ((cx + width / 2 - left) / resizedWidth).clamp(0.0, 1.0).toDouble();
    final y2 = ((cy + height / 2 - top) / resizedHeight).clamp(0.0, 1.0).toDouble();
    if (x2 <= x1 || y2 <= y1) continue;
    candidates.add({'classId': classId, 'score': confidence,
      'box': <double>[x1, y1, x2, y2]});
  }
  candidates.sort((a, b) => (b['score'] as double).compareTo(a['score'] as double));
  final kept = <Map<String, Object>>[];
  for (final candidate in candidates) {
    final duplicate = kept.any((other) =>
        other['classId'] == candidate['classId'] &&
        boxOverlap(other['box'] as List<double>, candidate['box'] as List<double>) > 0.45);
    if (!duplicate) kept.add(candidate);
    if (kept.length >= 30) break;
  }
  return {'boxes': kept, 'ratio': sourceWidth / sourceHeight,
    'prepareMs': prepareMs, 'inferenceMs': inferenceMs};
}

double boxOverlap(List<double> a, List<double> b) {
  final intersection = math.max(0.0, math.min(a[2], b[2]) - math.max(a[0], b[0])) *
      math.max(0.0, math.min(a[3], b[3]) - math.max(a[1], b[1]));
  final union = (a[2] - a[0]) * (a[3] - a[1]) +
      (b[2] - b[0]) * (b[3] - b[1]) - intersection;
  return union > 0 ? intersection / union : 0;
}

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
  Future<void>? _pending;
  late final Future<void> _initialization;
  bool _busy = false;
  bool _closed = false;
  bool _paused = false;
  String? _error;
  List<Detection> _boxes = [];
  final _guidanceCoordinator = GuidanceCoordinator(
    calibration: DistanceCalibration.samsungPerson,
  );
  // Latest frame interpretation, ready for future guidance consumers.
  ObstacleObservationBatch? observationBatch;
  final _priorityService = const ObstaclePriorityService();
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

  @override
  void initState() {
    super.initState();
    widget.controller.cameraMounted();
    WidgetsBinding.instance.addObserver(this);
    _initialization = _initialize();
  }

  Future<void> _initialize() async {
    try {
      final model = await Interpreter.fromAsset('assets/models/yolo_model.tflite',
          options: InterpreterOptions()
            ..threads = 2
            ..useNnApiForAndroid = true);
      _model = model;
      if (_closed) return;
      final input = model.getInputTensor(0);
      final output = model.getOutputTensor(0);
      if (!listEquals(input.shape, [1, 640, 640, 3]) ||
          !listEquals(output.shape, [1, 84, 8400]) ||
          input.type != TensorType.float32 || output.type != TensorType.float32) {
        throw StateError('Unexpected model tensors: ${input.shape}, ${output.shape}');
      }
      final cameras = await availableCameras();
      if (_closed) return;
      if (cameras.isEmpty) throw StateError('No camera available.');
      final rear = cameras.firstWhere(
          (c) => c.lensDirection == CameraLensDirection.back,
          orElse: () => cameras.first);
      final camera = CameraController(rear, ResolutionPreset.medium, enableAudio: false,
          imageFormatGroup: ImageFormatGroup.yuv420);
      _camera = camera;
      await camera.initialize();
      if (_closed) return;
      await camera.lockCaptureOrientation(DeviceOrientation.portraitUp);
      if (_closed) return;
      if (mounted) setState(() {});
      await camera.startImageStream((frame) {
        if (_busy || _closed || _paused || _error != null) return;
        _pending = _detect(frame);
      });
      unawaited(widget.controller.cameraReady());
    } catch (e, stack) {
      debugPrint('ListenVision initialization: $e\n$stack');
      if (mounted) {
        setState(() => _error = e.toString());
        widget.controller.reportCameraError();
      }
    }
  }

  Future<void> _detect(CameraImage frame) async {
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
        'planes': frame.planes.map((plane) => <String, Object>{
          'bytes': Uint8List.fromList(plane.bytes),
          'row': plane.bytesPerRow,
          'pixel': plane.bytesPerPixel ?? 1,
        }).toList(),
        'address': _model!.address,
      };
      final result = await compute(detectFrame, request);
      if (!mounted || _closed || _paused) return;
      final boxes = (result['boxes'] as List).cast<Map<String, Object>>();
      // Create reusable objects only after NMS, so suppressed duplicate
      // candidates cannot reach future guidance consumers.
      final detections = boxes.map((box) {
        final corners = box['box'] as List<double>;
        // These corners already describe the upright image in [0, 1]. Keep
        // that normalisation so geometry is independent of preview resolution.
        return Detection(
          className: cocoLabels[box['classId'] as int],
          confidence: box['score'] as double,
          x: (corners[0] + corners[2]) / 2,
          y: (corners[1] + corners[3]) / 2,
          width: corners[2] - corners[0],
          height: corners[3] - corners[1],
        );
      }).toList();
      // Match the worker's upright-image dimensions without changing its
      // preprocessing or using preview/model dimensions for frame context.
      final swapped = description.sensorOrientation == 90 ||
          description.sensorOrientation == 270;
      final batch = _guidanceCoordinator.createObservations(
        detections,
        receivedAt,
        swapped ? frame.height : frame.width,
        swapped ? frame.width : frame.height,
      );
      final decision = _priorityService.selectPriority(batch.observations);
      if (kDebugMode && decision == null) {
        _guidanceDiagnostics.report(null, audioAction: 'suppressed');
      }
      widget.controller.acceptDecision(decision, batch: batch);
      if (kDebugMode) {
        _logGuidanceDecision(decision);
        _logCalibrationMeasurements(batch);
        // Stable ordering prevents confidence-order changes from repeating
        // the same summary. Keep duplicate rows to reflect observation counts.
        final rows = batch.observations.map((observation) =>
            '- ${observation.category} / '
            '${PositionUtils.toReadableText(observation.position)} / '
            '${ProximityUtils.toReadableText(observation.proximity)} / '
            '${observation.distanceStatus.name}').toList()..sort();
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
        observationBatch = batch;
        guidanceDecision = decision;
        _imageRatio = result['ratio'] as double;
      });
    } catch (e, stack) {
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
    var changed = !_hasLoggedDecision || (decision == null) != (previous == null);
    if (decision != null && previous != null) {
      final current = decision.observation;
      final old = previous.observation;
      final distance = current.distanceMeters;
      final oldDistance = old.distanceMeters;
      changed = changed || decision.score != previous.score ||
          current.category != old.category ||
          current.position != old.position || current.proximity != old.proximity ||
          current.distanceStatus != old.distanceStatus ||
          (current.detection.x - old.detection.x).abs() >= 0.1 ||
          (current.detection.y - old.detection.y).abs() >= 0.1 ||
          (distance == null) != (oldDistance == null) ||
          (distance != null && oldDistance != null &&
              (distance - oldDistance).abs() >= math.max(0.2, oldDistance * 0.1));
    }
    if (!changed) return;
    _lastLoggedDecision = decision;
    _hasLoggedDecision = true;
    if (decision == null) {
      debugPrint('Guidance Decision: none');
      return;
    }
    final observation = decision.observation;
    debugPrint('Guidance Decision:\n'
        'Object: ${observation.category}\n'
        'Position: ${PositionUtils.toReadableText(observation.position)}\n'
        'Distance: ${observation.distanceMeters == null ? 'unknown' : '${observation.distanceMeters!.toStringAsFixed(1)} m'}\n'
        'Proximity: ${ProximityUtils.toReadableText(observation.proximity)}\n'
        'Priority score: ${decision.score}\n'
        'Message: ${decision.message}');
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

    final valid = detections.where((detection) =>
        detection.className.isNotEmpty &&
        detection.confidence.isFinite && detection.confidence >= 0 &&
        detection.confidence <= 1 &&
        [detection.x, detection.y, detection.width, detection.height]
            .every((value) => value.isFinite && value >= 0 && value <= 1) &&
        detection.width > 0 && detection.height > 0).toList()
      ..sort((a, b) {
        final labelOrder = a.className.compareTo(b.className);
        if (labelOrder != 0) return labelOrder;
        final heightOrder = a.height.compareTo(b.height);
        return heightOrder != 0 ? heightOrder : a.width.compareTo(b.width);
      });
    // Compare against the last logged sample so gradual changes accumulate.
    // Ignore confidence jitter; require the larger of 5% and 5 px.
    // Repeat stable samples after five seconds, subject to frame availability.
    var changed = imageWidth != _lastMeasurementWidth ||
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
    final cooldownElapsed = previousTime == null ||
        now.difference(previousTime) >= const Duration(seconds: 5);
    if (!changed && !cooldownElapsed) return;
    _lastMeasurementDetections = valid;
    _lastMeasurementWidth = imageWidth;
    _lastMeasurementHeight = imageHeight;
    _lastMeasurementLogAt = now;
    for (final detection in valid) {
      final observation = batch.observations.firstWhere(
          (observation) => identical(observation.detection, detection));
      debugPrint('Calibration Sample:\n'
          'Object: ${detection.className}\n'
          'Confidence: ${(detection.confidence * 100).round()}%\n'
          'Bounding box height: ${(detection.height * imageHeight).round()} px\n'
          'Bounding box width: ${(detection.width * imageWidth).round()} px\n'
          'Image height: $imageHeight px\n'
          'Image width: $imageWidth px\n'
          'Estimated distance: ${observation.distanceMeters == null ? 'unknown' : '${observation.distanceMeters!.toStringAsFixed(2)} metres'}\n'
          'Proximity: ${ProximityUtils.toReadableText(observation.proximity)}\n'
          'Status: ${observation.distanceStatus.name}');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _paused = state != AppLifecycleState.resumed;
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
        _model?.close();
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
  _BoxPainter(this.boxes, this.debugDiagnostics, this.observations);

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
          '${debugDiagnostics ? '${(detection.confidence * 100).round()}%' : ''}';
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
      oldDelegate.debugDiagnostics != debugDiagnostics;
}
