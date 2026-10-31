import 'dart:math' as math;
import 'dart:typed_data';
import '../models/detector_model.dart';
import '../models/obstacle_category.dart';

/// Upright source geometry. Tensor size and detector rules remain unchanged.
class YoloFrameGeometry {
  final int sourceWidth, sourceHeight, resizedWidth, resizedHeight, left, top;
  const YoloFrameGeometry(
    this.sourceWidth,
    this.sourceHeight,
    this.resizedWidth,
    this.resizedHeight,
    this.left,
    this.top,
  );
}

/// One reusable float32 input per worker. Padding is reset on every frame.
class YoloFrameBuffer {
  final DetectorModel model;
  final Float32List input;
  YoloFrameBuffer({this.model = DetectorModel.active})
    : input = Float32List(model.inputLength);

  /// Mean luma (0-255) of the last prepared frame, for low-light warnings.
  double meanLuminance = 0;
  YoloFrameGeometry prepare(Map<String, Object> request) {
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
    final edge = model.inputSize;
    final plane = edge * edge;
    final planar = model.channelsFirst;
    final scale = math.min(edge / sourceWidth, edge / sourceHeight);
    final resizedWidth = (sourceWidth * scale).round();
    final resizedHeight = (sourceHeight * scale).round();
    final left = (edge - resizedWidth) ~/ 2;
    final top = (edge - resizedHeight) ~/ 2;
    final input = this.input;
    input.fillRange(0, input.length, 114 / 255);
    var luminanceSum = 0.0;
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
        luminanceSum += luminance;
        final u = uBytes[(ry ~/ 2) * uStride + (rx ~/ 2) * uStep] - 128.0;
        final v = vBytes[(ry ~/ 2) * vStride + (rx ~/ 2) * vStep] - 128.0;
        final r = (luminance + 1.402 * v).clamp(0.0, 255.0) / 255;
        final gr =
            (luminance - 0.344136 * u - 0.714136 * v).clamp(0.0, 255.0) / 255;
        final b = (luminance + 1.772 * u).clamp(0.0, 255.0) / 255;
        final pixel = (y + top) * edge + x + left;
        if (planar) {
          input[pixel] = r;
          input[plane + pixel] = gr;
          input[2 * plane + pixel] = b;
        } else {
          final offset = pixel * 3;
          input[offset] = r;
          input[offset + 1] = gr;
          input[offset + 2] = b;
        }
      }
    }
    final pixels = resizedWidth * resizedHeight;
    meanLuminance = pixels > 0 ? luminanceSum / pixels : 0;
    return YoloFrameGeometry(
      sourceWidth,
      sourceHeight,
      resizedWidth,
      resizedHeight,
      left,
      top,
    );
  }
}

/// Channel-major [1, 4 + classes, anchors] output view: no nested output
/// allocation/copy. Only labels that map to a guidance category are kept.
List<Map<String, Object>> decodeYoloOutput(
  Float32List output,
  YoloFrameGeometry g, {
  DetectorModel model = DetectorModel.active,
}) {
  if (output.length != model.outputLength) {
    throw StateError('Unexpected output length');
  }
  final edge = model.inputSize;
  final anchors = model.anchors;
  final classCount = model.classCount;
  final threshold = model.confidenceThreshold;
  final left = g.left, top = g.top;
  final resizedWidth = g.resizedWidth, resizedHeight = g.resizedHeight;
  final candidates = <Map<String, Object>>[];
  for (var i = 0; i < anchors; i++) {
    var confidence = 0.0;
    var classId = 0;
    for (var c = 0; c < classCount; c++) {
      if (output[(c + 4) * anchors + i] > confidence) {
        confidence = output[(c + 4) * anchors + i];
        classId = c;
      }
    }
    if (confidence < threshold) continue;
    if (ObstacleCategory.fromLabel(model.labels[classId]) == null) continue;
    // Ultralytics TFLite exports use coordinates normalized to model input.
    final cx = output[0 * anchors + i] * edge;
    final cy = output[1 * anchors + i] * edge;
    final width = output[2 * anchors + i] * edge;
    final height = output[3 * anchors + i] * edge;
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
          boxOverlap(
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

double boxOverlap(List<double> a, List<double> b) {
  final intersection =
      math.max(0.0, math.min(a[2], b[2]) - math.max(a[0], b[0])) *
      math.max(0.0, math.min(a[3], b[3]) - math.max(a[1], b[1]));
  final union =
      (a[2] - a[0]) * (a[3] - a[1]) +
      (b[2] - b[0]) * (b[3] - b[1]) -
      intersection;
  return union > 0 ? intersection / union : 0;
}
