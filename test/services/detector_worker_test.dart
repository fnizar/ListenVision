import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:listenvision/services/detector_worker.dart';

class CountingProcessor implements DetectorProcessor {
  int calls = 0;
  @override
  Map<String, Object> process(Map<String, Object> frame) {
    calls++;
    if (frame['fail'] == true) throw StateError('test frame failure');
    final planes = frame['planes'] as List;
    return {
      'calls': calls,
      'first': ((planes.first as Map)['bytes'] as Uint8List).first,
    };
  }

  @override
  void close() {}
}

DetectorProcessor createProcessor(int _) => CountingProcessor();
DetectorProcessor failStartup(int _) => throw StateError('test init failure');
Map<String, Object> request(Uint8List bytes) => {
  'width': 2,
  'height': 2,
  'rotation': 0,
  'planes': [
    for (var i = 0; i < 3; i++)
      <String, Object>{'bytes': bytes, 'row': 2, 'pixel': 1},
  ],
};
void main() {
  test(
    'processor initialized once, snapshots transferred, overlap rejected, close waits',
    () async {
      final worker = await DetectorWorker.start(0, factory: createProcessor);
      final pixels = Uint8List.fromList([12, 25, 50, 100]);
      final first = worker.detect(request(pixels));
      pixels[0] = 255;
      await expectLater(worker.detect(request(pixels)), throwsStateError);
      expect(await first, {'calls': 1, 'first': 12});
      final second = worker.detect(request(pixels));
      final closing = worker.close();
      expect(await second, {'calls': 2, 'first': 255});
      await closing;
      await worker.close();
      await expectLater(worker.detect(request(pixels)), throwsStateError);
    },
  );
  test(
    'initialization and per-frame errors complete futures without hanging',
    () async {
      await expectLater(
        DetectorWorker.start(0, factory: failStartup),
        throwsStateError,
      );
      final worker = await DetectorWorker.start(0, factory: createProcessor);
      final frame = request(Uint8List(4));
      await expectLater(
        worker.detect({...frame, 'fail': true}),
        throwsStateError,
      );
      expect((await worker.detect(frame))['calls'], 2);
      await worker.close();
    },
  );
}
