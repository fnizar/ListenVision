import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:listenvision/models/coco_labels.dart';
import 'package:listenvision/services/yolo_frame_processor.dart';

// Frozen Phase 1 arithmetic/reference decoder, independent of the new buffer path.
(Float32List, YoloFrameGeometry) referencePrepare(Map<String, Object> request) {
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
  return (
    input,
    YoloFrameGeometry(
      sourceWidth,
      sourceHeight,
      resizedWidth,
      resizedHeight,
      left,
      top,
    ),
  );
}

List<Map<String, Object>> referenceDecode(
  Float32List output,
  YoloFrameGeometry g,
) {
  const edge = 640;
  final rows = List<List<double>>.generate(
    84,
    (i) => Float32List.sublistView(output, i * 8400, (i + 1) * 8400),
  );
  final left = g.left,
      top = g.top,
      resizedWidth = g.resizedWidth,
      resizedHeight = g.resizedHeight;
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
  return kept;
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

Map<String, Object> frame(int width, int height, int rotation, int step) {
  Map<String, Object> plane(int w, int h, int pixel, int seed) {
    final row = w * pixel + 3;
    return {
      'bytes': Uint8List.fromList(
        List.generate(row * h, (i) => (i * 17 + seed) % 256),
      ),
      'row': row,
      'pixel': pixel,
    };
  }

  return {
    'width': width,
    'height': height,
    'rotation': rotation,
    'planes': [
      plane(width, height, 1, 37),
      plane((width + 1) ~/ 2, (height + 1) ~/ 2, step, 61),
      plane((width + 1) ~/ 2, (height + 1) ~/ 2, step, 113),
    ],
  };
}

void main() {
  test(
    'reused input is byte-identical to Phase 1 across rotation/stride/letterboxing',
    () {
      final reusable = YoloFrameBuffer();
      final identity = reusable.input;
      for (final rotation in [0, 90, 180, 270]) {
        for (final step in [1, 2]) {
          for (final size in [(5, 3), (3, 5)]) {
            final request = frame(size.$1, size.$2, rotation, step);
            final expected = referencePrepare(request);
            final actual = reusable.prepare(request);
            expect(identical(identity, reusable.input), isTrue);
            expect(
              listEquals(
                reusable.input.buffer.asUint8List(),
                expected.$1.buffer.asUint8List(),
              ),
              isTrue,
              reason: 'rotation=$rotation step=$step size=$size',
            );
            expect(
              [
                actual.sourceWidth,
                actual.sourceHeight,
                actual.resizedWidth,
                actual.resizedHeight,
                actual.left,
                actual.top,
              ],
              [
                expected.$2.sourceWidth,
                expected.$2.sourceHeight,
                expected.$2.resizedWidth,
                expected.$2.resizedHeight,
                expected.$2.left,
                expected.$2.top,
              ],
            );
          }
        }
      }
    },
  );
  test(
    'flat output preserves argmax, whitelist, confidence, restoration and class-aware NMS',
    () {
      final output = Float32List(84 * 8400);
      void put(
        int i,
        int c,
        double score,
        double x,
        double y,
        double w,
        double h,
      ) {
        output[i] = x;
        output[8400 + i] = y;
        output[16800 + i] = w;
        output[25200 + i] = h;
        output[(c + 4) * 8400 + i] = score;
      }

      put(0, 0, 0.95, 0.5, 0.5, 0.2, 0.3);
      put(1, 0, 0.9, 0.5, 0.5, 0.2, 0.3); // same-class suppression
      put(2, 56, 0.9, 0.5, 0.5, 0.2, 0.3); // different class retained
      put(3, 15, 0.99, 0.4, 0.4, 0.2, 0.2);
      output[4 * 8400 + 3] =
          0.8; // A stronger disallowed class must not become person.
      put(4, 1, 0.59, 0.3, 0.4, 0.1, 0.1);
      put(5, 2, 0.60, 0.1, 0.2, 1.4, 0.3);
      put(6, 5, 0.9, 0.5, 0.5, 0, 0.2);
      for (final request in [frame(5, 3, 0, 1), frame(3, 5, 90, 2)]) {
        final geometry = referencePrepare(request).$2;
        expect(
          decodeYoloOutput(output, geometry),
          referenceDecode(output, geometry),
        );
      }
    },
  );
  test(
    '30-box cap, sorting and all eight allowed raw labels remain unchanged',
    () {
      final output = Float32List(84 * 8400);
      final classes = [0, 56, 60, 1, 2, 3, 5, 7];
      for (var i = 0; i < 50; i++) {
        output[i] = (i % 10 + 0.5) / 10;
        output[8400 + i] = (i ~/ 10 + 0.5) / 5;
        output[16800 + i] = 0.02;
        output[25200 + i] = 0.02;
        output[(classes[i % classes.length] + 4) * 8400 + i] = 0.99 - i / 1000;
      }
      const geometry = YoloFrameGeometry(640, 640, 640, 640, 0, 0);
      final boxes = decodeYoloOutput(output, geometry);
      expect(boxes, referenceDecode(output, geometry));
      expect(boxes, hasLength(30));
    },
  );
}
