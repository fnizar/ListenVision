// ignore_for_file: avoid_print
// Historical Phase 1 control; used only by the Samsung benchmark entrypoint.
import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:convert';
import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:camera/camera.dart';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:listenvision/models/coco_labels.dart';
import 'package:listenvision/services/detector_worker.dart';

Map<String, Object> legacyDetectFrame(Map<String, Object> request) {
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
    final sy = ((y + 0.5) * sourceHeight / resizedHeight)
        .floor()
        .clamp(0, sourceHeight - 1)
        .toInt();
    for (var x = 0; x < resizedWidth; x++) {
      final sx = ((x + 0.5) * sourceWidth / resizedWidth)
          .floor()
          .clamp(0, sourceWidth - 1)
          .toInt();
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
      input[offset + 1] =
          (luminance - 0.344136 * u - 0.714136 * v).clamp(0.0, 255.0) / 255;
      input[offset + 2] = (luminance + 1.772 * u).clamp(0.0, 255.0) / 255;
    }
  }
  final prepareUs = prepareWatch.elapsedMicroseconds;
  final packingWatch = Stopwatch()..start();
  // Parent owns and closes the interpreter after this worker finishes.
  final interpreter = Interpreter.fromAddress(
    request['address'] as int,
    allocated: true,
  );
  final output = [List.generate(84, (_) => List<double>.filled(8400, 0))];
  final shapedInput = input.reshape([1, edge, edge, 3]);
  final packingUs = packingWatch.elapsedMicroseconds;
  final inferenceWatch = Stopwatch()..start();
  // TFLite call duration includes marshalling; it is not a pure kernel timer.
  interpreter.run(shapedInput, output);
  final inferenceUs = inferenceWatch.elapsedMicroseconds;
  final postWatch = Stopwatch()..start();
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
    final x1 = ((cx - width / 2 - left) / resizedWidth)
        .clamp(0.0, 1.0)
        .toDouble();
    final y1 = ((cy - height / 2 - top) / resizedHeight)
        .clamp(0.0, 1.0)
        .toDouble();
    final x2 = ((cx + width / 2 - left) / resizedWidth)
        .clamp(0.0, 1.0)
        .toDouble();
    final y2 = ((cy + height / 2 - top) / resizedHeight)
        .clamp(0.0, 1.0)
        .toDouble();
    if (x2 <= x1 || y2 <= y1) continue;
    candidates.add({
      'classId': classId,
      'score': confidence,
      'box': <double>[x1, y1, x2, y2],
    });
  }
  candidates.sort(
    (a, b) => (b['score'] as double).compareTo(a['score'] as double),
  );
  final kept = <Map<String, Object>>[];
  for (final candidate in candidates) {
    final duplicate = kept.any(
      (other) =>
          other['classId'] == candidate['classId'] &&
          legacyBoxOverlap(
                other['box'] as List<double>,
                candidate['box'] as List<double>,
              ) >
              0.45,
    );
    if (!duplicate) kept.add(candidate);
    if (kept.length >= 30) break;
  }
  return {
    'boxes': kept,
    'ratio': sourceWidth / sourceHeight,
    'prepareUs': prepareUs,
    'packingUs': packingUs,
    'inferenceUs': inferenceUs,
    'postUs': postWatch.elapsedMicroseconds,
    if (request['verifyOutput'] == true)
      'rawOutput': TransferableTypedData.fromList([
        Float32List.fromList(
          rows.expand((r) => r).toList(),
        ).buffer.asUint8List(),
      ]),
  };
}

double legacyBoxOverlap(List<double> a, List<double> b) {
  final intersection =
      math.max(0.0, math.min(a[2], b[2]) - math.max(a[0], b[0])) *
      math.max(0.0, math.min(a[3], b[3]) - math.max(a[1], b[1]));
  final union =
      (a[2] - a[0]) * (a[3] - a[1]) +
      (b[2] - b[0]) * (b[3] - b[1]) -
      intersection;
  return union > 0 ? intersection / union : 0;
}

/// Controlled microbenchmark: one camera snapshot, same bytes for every mode.
/// Does not change the normal application entrypoint, model or detection rules.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SizedBox()); // Benchmark-only entrypoint; no product UI changes.
  try {
    final cameras = await availableCameras();
    final rear = cameras.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.back,
    );
    final camera = CameraController(
      rear,
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.yuv420,
    );
    final frozen = Completer<Map<String, Object>>();
    try {
      await camera.initialize();
      await camera.lockCaptureOrientation(DeviceOrientation.portraitUp);
      await camera.startImageStream((frame) {
        if (frozen.isCompleted) return;
        frozen.complete({
          'width': frame.width,
          'height': frame.height,
          'rotation': rear.sensorOrientation,
          'planes': frame.planes
              .map(
                (p) => <String, Object>{
                  'bytes': Uint8List.fromList(p.bytes),
                  'row': p.bytesPerRow,
                  'pixel': p.bytesPerPixel ?? 1,
                },
              )
              .toList(),
        });
      });
      await frozen.future.timeout(const Duration(seconds: 20));
      await camera.stopImageStream();
    } finally {
      await camera.dispose();
    }
    final frame = await frozen.future;
    const runs = int.fromEnvironment('BENCH_RUNS', defaultValue: 10);
    const warmup = 3;
    print(
      'ListenVisionBench protocol=frozen_camera_frame_v1 width=${frame['width']} '
      'height=${frame['height']} rotation=${frame['rotation']} warmup=$warmup runs=$runs '
      'actual_delegate=unverified fallback=unverified',
    );
    // Repeat ABBA/order-reversed runs externally for controlled thermal comparisons.
    const reverse = bool.fromEnvironment('BENCH_REVERSE');
    for (final nnapi in reverse ? [false, true] : [true, false]) {
      Float32List? reference;
      for (final direct in reverse ? [true, false] : [false, true]) {
        final options = InterpreterOptions()
          ..threads = 2
          ..useNnApiForAndroid = nnapi;
        Interpreter? model;
        DetectorWorker? worker;
        try {
          model = await Interpreter.fromAsset(
            'assets/models/yolo_model.tflite',
            options: options,
          );
          if (direct) worker = await DetectorWorker.start(model.address);
          Future<Map<String, Object>> run(bool verify) => direct
              ? worker!.detect({...frame, 'verifyOutput': verify})
              : compute(legacyDetectFrame, {
                  ...frame,
                  'address': model!.address,
                  'verifyOutput': verify,
                  'planes': [
                    for (final p in (frame['planes'] as List).cast<Map>())
                      <String, Object>{
                        'bytes': Uint8List.fromList(p['bytes'] as Uint8List),
                        'row': p['row'] as int,
                        'pixel': p['pixel'] as int,
                      },
                  ],
                });
          final checked = await run(true);
          final raw = (checked['rawOutput'] as TransferableTypedData)
              .materialize()
              .asFloat32List();
          if (reference == null) {
            reference = raw;
          } else {
            var maxError = 0.0;
            var different = 0;
            for (var i = 0; i < raw.length; i++) {
              final error = (raw[i] - reference[i]).abs();
              if (!error.isFinite) {
                throw StateError('Non-finite output comparison');
              }
              maxError = math.max(maxError, error);
              if (error != 0) different++;
            }
            print(
              'ListenVisionBench parity nnapi_requested=$nnapi '
              'values=${raw.length} different=$different max_abs_error=$maxError',
            );
            if (different != 0) {
              throw StateError('Same-backend raw output parity failed');
            }
          }
          for (var i = 0; i < warmup + runs; i++) {
            if (WidgetsBinding.instance.lifecycleState !=
                AppLifecycleState.resumed) {
              throw StateError(
                'Benchmark backgrounded: invalidate run and repeat with screen awake',
              );
            }
            final watch = Stopwatch()..start();
            final result = await run(false);
            final total = watch.elapsedMicroseconds;
            if (WidgetsBinding.instance.lifecycleState !=
                AppLifecycleState.resumed) {
              throw StateError(
                'Benchmark backgrounded during sample: invalidate run',
              );
            }
            if (i >= warmup) {
              final sample = {
                'nnapi_requested': nnapi, 'threads': 2,
                'path': direct
                    ? 'persistent_direct_tensor_v2'
                    : 'phase1_compute_run_v1',
                'sample': i - warmup, 'roundtrip_us': total,
                'prepare_us': result['prepareUs'],
                'packing_us': result['packingUs'],
                // v1 includes input/output conversion, v2 is native invoke only.
                'inference_scope': direct
                    ? 'native_invoke_only'
                    : 'run_including_marshalling',
                'inference_us': result['inferenceUs'],
                'output_view_us': result['outputReadUs'],
                'post_us': result['postUs'],
                'detections': (result['boxes'] as List).length,
              };
              print('ListenVisionBench ${jsonEncode(sample)}');
            }
          }
        } finally {
          await worker?.close();
          model?.close();
          options.delete();
        }
      }
    }
    print('ListenVisionBench DONE');
  } catch (error, stack) {
    print('ListenVisionBench FAILED $error\n$stack');
  }
}
