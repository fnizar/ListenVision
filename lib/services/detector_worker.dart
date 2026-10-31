import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:tflite_flutter/tflite_flutter.dart';
import '../models/detector_model.dart';
import 'yolo_frame_processor.dart';

/// Injectable only to exercise worker lifecycle without a native TFLite library.
abstract class DetectorProcessor {
  Map<String, Object> process(Map<String, Object> frame);
  void close();
}

class _NativeProcessor implements DetectorProcessor {
  final Interpreter interpreter;
  final YoloFrameBuffer buffer = YoloFrameBuffer();
  late final Tensor input = interpreter.getInputTensor(0);
  late final Tensor output = interpreter.getOutputTensor(0);
  _NativeProcessor(int address)
    : interpreter = Interpreter.fromAddress(address, allocated: true) {
    // fromAddress allocates in tflite_flutter 0.12.1, even with allocated:true.
    // Do that ONCE at startup, never for individual frames.
    if (input.numBytes() != DetectorModel.active.inputLength * 4 ||
        output.numBytes() != DetectorModel.active.outputLength * 4 ||
        input.type != TensorType.float32 ||
        output.type != TensorType.float32) {
      throw StateError('Unexpected float32 tensor contract');
    }
  }

  @override
  Map<String, Object> process(Map<String, Object> frame) {
    final total = Stopwatch()..start();
    final prepare = Stopwatch()..start();
    final geometry = buffer.prepare(frame);
    final prepareUs = prepare.elapsedMicroseconds;
    final packing = Stopwatch()..start();
    // Direct typed bytes avoid shape walking, boxing and temporary native buffers.
    input.data = buffer.input.buffer.asUint8List();
    final packingUs = packing.elapsedMicroseconds;
    final invocation = Stopwatch()..start();
    interpreter.invoke();
    final invokeUs = invocation.elapsedMicroseconds;
    final read = Stopwatch()..start();
    // Reacquire after invoke: never retain a pointer/view across invocations.
    final bytes = output.data;
    final values = bytes.buffer.asFloat32List(
      bytes.offsetInBytes,
      bytes.lengthInBytes ~/ 4,
    );
    final outputReadUs = read.elapsedMicroseconds;
    final post = Stopwatch()..start();
    final boxes = decodeYoloOutput(values, geometry);
    final postUs = post.elapsedMicroseconds;
    return {
      'boxes': boxes,
      'ratio': geometry.sourceWidth / geometry.sourceHeight,
      'meanLuminance': buffer.meanLuminance,
      'prepareUs': prepareUs,
      'packingUs': packingUs,
      'inferenceUs': invokeUs,
      'outputReadUs': outputReadUs,
      'postUs': postUs,
      'workerTotalUs': total.elapsedMicroseconds,
      if (frame['verifyOutput'] == true)
        'rawOutput': TransferableTypedData.fromList([bytes]),
    };
  }

  @override
  void close() {
    // Borrowed native interpreter: CameraScreen/benchmark owns deletion and must
    // await worker.close() before closing its parent interpreter.
  }
}

DetectorProcessor _nativeProcessor(int address) => _NativeProcessor(address);

/// One persistent isolate + one reusable processor. Rejects overlap, no queue.
class DetectorWorker {
  final ReceivePort _replies = ReceivePort();
  final Completer<SendPort> _ready = Completer<SendPort>();
  late final StreamSubscription<Object?> _subscription;
  Isolate? _isolate;
  SendPort? _commands;
  Completer<Map<String, Object>>? _pending;
  Completer<void>? _closedReply;
  Future<void>? _closing;
  Object? _terminalError;
  bool _disposed = false;
  DetectorWorker._() {
    _subscription = _replies.listen(_receive);
  }

  static Future<DetectorWorker> start(
    int address, {
    DetectorProcessor Function(int) factory = _nativeProcessor,
  }) async {
    final worker = DetectorWorker._();
    try {
      await Future.wait<dynamic>([
        Isolate.spawn(
          _main,
          (worker._replies.sendPort, address, factory),
          onError: worker._replies.sendPort,
          onExit: worker._replies.sendPort,
          debugName: 'ListenVisionDetector',
        ).then((value) => worker._isolate = value),
        worker._ready.future,
      ]);
      return worker;
    } catch (_) {
      await worker._disposePorts();
      rethrow;
    }
  }

  void _receive(Object? message) {
    if (message is SendPort) {
      _commands = message;
      _ready.complete(message);
    } else if (message == 'closed') {
      _closedReply?.complete();
    } else if (message is Map && message.containsKey('result')) {
      _pending?.complete((message['result'] as Map).cast<String, Object>());
    } else if (message is Map && message.containsKey('error')) {
      final error = StateError('${message['error']}');
      if (!_ready.isCompleted) {
        _terminalError = error;
        _ready.completeError(error);
      } else {
        _pending?.completeError(error);
      }
    } else {
      final error = StateError('Detector worker exited: $message');
      _terminalError = error;
      if (!_ready.isCompleted) _ready.completeError(error);
      if (_pending != null && !_pending!.isCompleted) {
        _pending!.completeError(error);
      }
      if (_closedReply != null && !_closedReply!.isCompleted) {
        _closedReply!.completeError(error);
      }
    }
  }

  Future<Map<String, Object>> detect(Map<String, Object> request) async {
    if (_closing != null || _disposed || _terminalError != null) {
      throw StateError('Worker closed');
    }
    if (_pending != null) {
      throw StateError('Detector already has a frame in flight');
    }
    final reply = _pending = Completer<Map<String, Object>>();
    try {
      final planes = (request['planes'] as List).cast<Map<String, Object>>();
      // Exactly one owned snapshot before returning the camera callback. Transfer
      // it rather than cloning every plane again during isolate serialization.
      final pixels = TransferableTypedData.fromList([
        for (final p in planes) p['bytes'] as Uint8List,
      ]);
      _commands!.send({
        ...request,
        'pixels': pixels,
        'planes': [
          for (final p in planes)
            {
              'length': (p['bytes'] as Uint8List).length,
              'row': p['row']!,
              'pixel': p['pixel']!,
            },
        ],
      });
      return await reply.future;
    } finally {
      _pending = null;
    }
  }

  Future<void> close() => _closing ??= _close();
  Future<void> _close() async {
    try {
      try {
        await _pending?.future;
      } catch (_) {
        /* Still release the worker. */
      }
      if (_terminalError == null && !_disposed) {
        _closedReply = Completer<void>();
        _commands!.send(null);
        await _closedReply!.future;
      }
    } finally {
      await _disposePorts();
    }
  }

  Future<void> _disposePorts() async {
    _disposed = true;
    _isolate?.kill();
    _replies.close();
    await _subscription.cancel();
  }

  static Future<void> _main(
    (SendPort, int, DetectorProcessor Function(int)) init,
  ) async {
    final (parent, address, factory) = init;
    final commands = ReceivePort();
    DetectorProcessor? processor;
    try {
      processor = factory(address);
      parent.send(commands.sendPort);
      await for (final message in commands) {
        if (message == null) break;
        try {
          final request = (message as Map).cast<String, Object>();
          final bytes = (request['pixels'] as TransferableTypedData)
              .materialize()
              .asUint8List();
          var offset = 0;
          final planes = <Map<String, Object>>[];
          for (final p in (request['planes'] as List).cast<Map>()) {
            final length = p['length'] as int;
            planes.add({
              'bytes': Uint8List.sublistView(bytes, offset, offset + length),
              'row': p['row'] as int,
              'pixel': p['pixel'] as int,
            });
            offset += length;
          }
          if (offset != bytes.length) throw StateError('Invalid plane lengths');
          parent.send({
            'result': processor.process({...request, 'planes': planes}),
          });
        } catch (error) {
          parent.send({'error': error.toString()});
        }
      }
    } catch (error) {
      parent.send({'error': error.toString()});
    } finally {
      processor?.close();
      commands.close();
      parent.send('closed');
    }
  }
}
