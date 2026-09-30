import 'dart:async';
import 'dart:io';
import 'dart:math' as math;


import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

import '../models/coco_labels.dart';

// Initial diagnostic baseline: repeatedly detect on camera snapshots while
// keeping the live preview visible. This is intentionally slower than a
// continuous image-stream implementation, but avoids Android YUV conversion
// differences while verifying model input, decoding, and box alignment.
Map<String, Object> detectSnapshot(Map<String, Object> request) {
  final decoded = img.decodeImage(request['bytes'] as Uint8List);
  if (decoded == null) throw StateError('Could not decode camera image.');
  final source = img.bakeOrientation(decoded);
  const edge = 640;
  final scale = math.min(edge / source.width, edge / source.height);
  final resizedWidth = (source.width * scale).round();
  final resizedHeight = (source.height * scale).round();
  final resized = img.copyResize(source,
      width: resizedWidth, height: resizedHeight,
      interpolation: img.Interpolation.linear);
  final left = (edge - resizedWidth) ~/ 2;
  final top = (edge - resizedHeight) ~/ 2;
  final input = Float32List(edge * edge * 3);
  input.fillRange(0, input.length, 114 / 255);
  for (var y = 0; y < resizedHeight; y++) {
    for (var x = 0; x < resizedWidth; x++) {
      final pixel = resized.getPixel(x, y);
      final offset = ((y + top) * edge + x + left) * 3;
      input[offset] = pixel.r / 255;
      input[offset + 1] = pixel.g / 255;
      input[offset + 2] = pixel.b / 255;
    }
  }
  // Parent owns and closes the interpreter after this worker finishes.
  final interpreter = Interpreter.fromAddress(
      request['address'] as int, allocated: true);
  final output = [List.generate(84, (_) => List<double>.filled(8400, 0))];
  interpreter.run(input.reshape([1, edge, edge, 3]), output);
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
  return {'boxes': kept, 'ratio': source.width / source.height};
}

double boxOverlap(List<double> a, List<double> b) {
  final intersection = math.max(0.0, math.min(a[2], b[2]) - math.max(a[0], b[0])) *
      math.max(0.0, math.min(a[3], b[3]) - math.max(a[1], b[1]));
  final union = (a[2] - a[0]) * (a[3] - a[1]) +
      (b[2] - b[0]) * (b[3] - b[1]) - intersection;
  return union > 0 ? intersection / union : 0;
}

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});
  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> with WidgetsBindingObserver {
  CameraController? _camera;
  Interpreter? _model;
  Timer? _timer;
  Future<void>? _pending;
  late final Future<void> _initialization;
  bool _busy = false;
  bool _closed = false;
  bool _paused = false;
  String? _error;
  String _status = 'Loading camera and model...';
  List<Map<String, Object>> _boxes = [];
  double? _imageRatio;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initialization = _initialize();
  }

  Future<void> _initialize() async {
    try {
      final model = await Interpreter.fromAsset('assets/models/yolo_model.tflite',
          options: InterpreterOptions()..threads = 2);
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
      final camera = CameraController(rear, ResolutionPreset.medium, enableAudio: false);
      _camera = camera;
      await camera.initialize();
      if (_closed) return;
      await camera.lockCaptureOrientation(DeviceOrientation.portraitUp);
      if (_closed) return;
      setState(() => _status = 'Ready. Point at a person, chair, or bottle.');
      _timer = Timer.periodic(const Duration(milliseconds: 700), (_) {
        if (!_busy && !_closed && !_paused && _error == null) {
          _pending = _detect();
        }
      });
    } catch (e, stack) {
      debugPrint('ListenVision initialization: $e\n$stack');
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _detect() async {
    _busy = true;
    final stopwatch = Stopwatch()..start();
    try {
      final picture = await _camera!.takePicture();
      late final Uint8List bytes;
      try {
        bytes = await picture.readAsBytes();
      } finally {
        final temporary = File(picture.path);
        if (await temporary.exists()) await temporary.delete();
      }
      if (_closed) return;
      final result = await compute(detectSnapshot,
          <String, Object>{'bytes': bytes, 'address': _model!.address});
      if (!mounted || _closed || _paused) return;
      final boxes = (result['boxes'] as List).cast<Map<String, Object>>();
      setState(() {
        _boxes = boxes;
        _imageRatio = result['ratio'] as double;
        _status = '${boxes.length} objects | ${stopwatch.elapsedMilliseconds} ms per update';
      });
    } catch (e, stack) {
      debugPrint('ListenVision detection: $e\n$stack');
      if (mounted && !_closed) setState(() => _error = e.toString());
    } finally {
      _busy = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _paused = state != AppLifecycleState.resumed;
    if (_paused && mounted) setState(() => _boxes = []);
  }

  @override
  void dispose() {
    _closed = true;
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_release());
    super.dispose();
  }

  Future<void> _release() async {
    await _initialization;
    await _pending;
    // Initialization might still be completing. Its closed checks stop setup;
    // any already-created resources are released here.
    await _camera?.dispose();
    _model?.close();
  }

  @override
  Widget build(BuildContext context) {
    final camera = _camera;
    return Scaffold(
      appBar: AppBar(title: const Text('ListenVision Camera')),
      body: Column(children: [
        Expanded(child: _error != null
            ? Center(child: Padding(padding: const EdgeInsets.all(20),
                child: SelectableText('Detection error:\n$_error\n\nClose and restart the app.')))
            : camera == null || !camera.value.isInitialized
                ? const Center(child: CircularProgressIndicator())
                : Center(child: AspectRatio(
                    aspectRatio: _imageRatio ?? 1 / camera.value.aspectRatio,
                    child: Stack(fit: StackFit.expand, children: [
                      CameraPreview(camera),
                      IgnorePointer(child: CustomPaint(painter: _BoxPainter(_boxes))),
                    ])))),
        Padding(padding: const EdgeInsets.all(14), child: Text(_status)),
      ]),
    );
  }
}

class _BoxPainter extends CustomPainter {
  final List<Map<String, Object>> boxes;
  _BoxPainter(this.boxes);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.greenAccent..style = PaintingStyle.stroke..strokeWidth = 3;
    for (final detection in boxes) {
      final b = detection['box'] as List<double>;
      final rect = Rect.fromLTRB(b[0] * size.width, b[1] * size.height,
          b[2] * size.width, b[3] * size.height);
      canvas.drawRect(rect, paint);
      final label = '${cocoLabels[detection['classId'] as int]} '
          '${((detection['score'] as double) * 100).round()}%';
      final text = TextPainter(text: TextSpan(text: label,
          style: const TextStyle(color: Colors.black, fontSize: 14,
              fontWeight: FontWeight.bold)), textDirection: TextDirection.ltr)
        ..layout(maxWidth: size.width);
      final x = rect.left.clamp(0.0, math.max(0.0, size.width - text.width - 8)).toDouble();
      final y = math.max(0.0, rect.top - text.height - 8);
      canvas.drawRect(Rect.fromLTWH(x, y, text.width + 8, text.height + 8),
          Paint()..color = Colors.greenAccent);
      text.paint(canvas, Offset(x + 4, y + 4));
    }
  }

  @override
  bool shouldRepaint(covariant _BoxPainter oldDelegate) => oldDelegate.boxes != boxes;
}
