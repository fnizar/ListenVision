import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart';
import 'package:listenvision/services/audio_guidance_service.dart';
import 'package:listenvision/services/guidance_diagnostics.dart';
import 'audio_guidance_service_test.dart' show FakeSpeech, warning;

class FailingSpeech extends FakeSpeech {
  @override
  Future<void> speak(String message) async => throw StateError('rejected');
}

class SlowStopSpeech extends FakeSpeech {
  final stopped = Completer<void>();
  @override
  Future<void> stop() async {
    stops++;
    if (stops == 1) await stopped.future;
  }
}

void main() {
  testWidgets(
    'completed frame records are emitted once; TTS and drops never replay them',
    (tester) async {
      final logs = <String>[];
      final previous = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {
        logs.add(message ?? '');
      };
      addTearDown(() => debugPrint = previous);
      var now = 0;
      final d = GuidanceDiagnostics(monotonicMicros: () => now);
      d.addListener(() {});
      final first = d.receiveFrame()!;
      d.finishFrame(first);
      d.finishFrame(first);
      now = 10000;
      d.receiveFrame(droppedReason: 'busy');
      d.platformEvent('speech_started');
      d.platformEvent('speech_completed');
      first.audio('request_accepted');
      now = 300000;
      await tester.pump(const Duration(milliseconds: 300));
      expect(logs.where((s) => s.startsWith('ListenVisionPerf')).length, 1);
      expect(logs.where((s) => s.startsWith('ListenVisionTts')).length, 2);
      final second = d.receiveFrame()!;
      d.finishFrame(second);
      now = 600000;
      await tester.pump(const Duration(milliseconds: 300));
      expect(logs.where((s) => s.startsWith('ListenVisionPerf')).length, 2);
      expect(
        logs
            .where((s) => s.startsWith('ListenVisionPerf'))
            .every((s) => !s.contains('global_tts')),
        isTrue,
      );
      expect(d.receivedFrames, 3);
      expect(d.processedFrames, 2);
      expect(d.droppedFrames, 1);
      expect(d.failedFrames, 0);
      d.dispose();
      debugPrint = previous;
    },
  );

  test(
    'superseded audio retains its original frame and only latest request speaks',
    () async {
      final diagnostics = GuidanceDiagnostics();
      final engine = SlowStopSpeech();
      final audio = AudioGuidanceService(engine: engine);
      final old = diagnostics.receiveFrame()!;
      audio.submit(warning(), frame: old);
      await pumpEventQueue();
      final latest = diagnostics.receiveFrame()!;
      audio.submit(warning(label: 'chair'), frame: latest);
      engine.stopped.complete();
      await pumpEventQueue();
      expect(engine.messages, ['Chair ahead, nearby']);
      expect(old.audioEvents.last.status, 'superseded');
      expect(latest.audioEvents.last.status, 'request_accepted');
      await audio.dispose();
      diagnostics.dispose();
    },
  );
  test(
    'failed and discarded frames are counted separately, stale sessions ignored',
    () {
      final diagnostics = GuidanceDiagnostics();
      final failed = diagnostics.receiveFrame()!;
      diagnostics.finishFrame(failed, error: 'processing_failed');
      final discarded = diagnostics.receiveFrame()!;
      diagnostics.finishFrame(discarded, discarded: true);
      expect(diagnostics.failedFrames, 1);
      expect(diagnostics.discardedFrames, 1);
      expect(diagnostics.processedFrames, 0);
      final late = diagnostics.receiveFrame()!;
      diagnostics.resetSession();
      diagnostics.finishFrame(late);
      expect(diagnostics.latestFrame, isNull);
      expect(diagnostics.processedFrames, 0);
      diagnostics.dispose();
    },
  );

  test('frame IDs, counters and monotonic receipt timings are honest', () {
    var now = 1000;
    final diagnostics = GuidanceDiagnostics(monotonicMicros: () => now);
    final first = diagnostics.receiveFrame()!;
    expect(diagnostics.receiveFrame(droppedReason: 'busy'), isNull);
    now = 4000;
    first.preprocessingUs = 1000;
    first.inferenceCallUs = 500;
    first.audio('requested');
    now = 4500;
    first.audio('request_accepted');
    diagnostics.finishFrame(first);
    diagnostics.finishFrame(first);
    expect(first.receiveToAudioRequestUs, 3000);
    expect(first.totalUs, 3500);
    expect(diagnostics.processedFrames, 1);
    expect(diagnostics.droppedFrames, 1);
    expect(diagnostics.receiveFrame()!.frameId, 3);
    expect(
      diagnostics.developerSummary,
      contains('Sensor capture to audio request: unavailable'),
    );
    expect(diagnostics.developerSummary, contains('request_accepted'));
    expect(
      diagnostics.developerSummary,
      contains('Detections (post-NMS): unavailable'),
    );
    diagnostics.dispose();
  });
  test(
    'late audio and uncorrelated platform callbacks cannot relabel a newer frame',
    () {
      var now = 0;
      final diagnostics = GuidanceDiagnostics(monotonicMicros: () => now);
      final old = diagnostics.receiveFrame()!;
      diagnostics.finishFrame(old);
      now = 100;
      final current = diagnostics.receiveFrame()!;
      diagnostics.finishFrame(current);
      now = 200;
      old.audio('request_accepted');
      diagnostics.platformEvent('speech_completed');
      expect(diagnostics.latestFrame, same(current));
      expect(current.audioEvents, isEmpty);
      expect(current.receiveToAudioRequestUs, isNull);
      expect(diagnostics.developerSummary, contains('uncorrelated'));
      diagnostics.resetSession();
      old.audio('failed');
      expect(diagnostics.latestFrame, isNull);
      diagnostics.dispose();
    },
  );
  testWidgets(
    'developer snapshots throttle updates and dispose pending timers',
    (tester) async {
      var now = 0;
      final diagnostics = GuidanceDiagnostics(monotonicMicros: () => now);
      var updates = 0;
      diagnostics.addListener(() => updates++);
      final first = diagnostics.receiveFrame()!;
      diagnostics.finishFrame(first);
      final original = diagnostics.developerSummary;
      now = 10000;
      final second = diagnostics.receiveFrame()!;
      second.detectionCount = 7;
      diagnostics.finishFrame(second);
      expect(updates, 1);
      expect(diagnostics.developerSummary, original);
      now = 260000;
      await tester.pump(const Duration(milliseconds: 250));
      expect(updates, 2);
      expect(
        diagnostics.developerSummary,
        contains('Detections (post-NMS): 7'),
      );
      now += 100;
      diagnostics.platformEvent('speech_started');
      diagnostics.dispose();
      await tester.pump(const Duration(seconds: 1));
      expect(updates, 2);
    },
  );
  test(
    'request acceptance, cooldown and failure keep explicit per-frame statuses',
    () async {
      final diagnostics = GuidanceDiagnostics();
      final engine = FakeSpeech();
      final audio = AudioGuidanceService(
        engine: engine,
        now: () => DateTime.utc(2026),
      );
      final first = diagnostics.receiveFrame()!;
      audio.submit(warning(), frame: first);
      await pumpEventQueue();
      expect(first.audioEvents.map((e) => e.status), [
        'requested',
        'speak_invoked',
        'request_accepted',
      ]);
      final second = diagnostics.receiveFrame()!;
      audio.submit(warning(), frame: second);
      await pumpEventQueue();
      expect(second.suppressionReason, 'cooldown');
      final failed = AudioGuidanceService(engine: FailingSpeech());
      final third = diagnostics.receiveFrame()!;
      failed.submit(warning(), frame: third);
      await pumpEventQueue();
      expect(third.audioEvents.last.status, 'failed');
      await audio.dispose();
      await failed.dispose();
      diagnostics.dispose();
    },
  );
}
