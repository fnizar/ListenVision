import 'dart:async';
import 'package:flutter/foundation.dart';
import '../models/guidance_decision.dart';
import '../utils/position_utils.dart';
import '../utils/proximity_utils.dart';
import 'temporal_guidance_service.dart';

/// One frame's application-monotonic trace, never a sensor capture timestamp.
/// Kept separate from detection/guidance contracts and bounded audio scheduling.
class GuidanceFrameTrace {
  final GuidanceDiagnostics _owner;
  final int _session;
  final int frameId;
  final int receivedUs;
  int? preprocessingUs, tensorPackingUs, inferenceCallUs, postprocessingUs;
  int? guidanceUs, selectionUs, totalUs, completedUs, audioRequestUs;
  int? outputReadUs, workerTotalUs, workerRoundtripUs;
  int? detectionCount;
  GuidanceDecision? decision;
  String temporalState = 'unknown';
  double? corridorStart, corridorEnd;
  String suppressionReason = 'processing';
  final List<({String status, int atUs, String? reason})> _audio = [];

  GuidanceFrameTrace._(
    this._owner,
    this._session,
    this.frameId,
    this.receivedUs,
  );

  List<({String status, int atUs, String? reason})> get audioEvents =>
      List.unmodifiable(_audio);
  int? get receiveToAudioRequestUs =>
      audioRequestUs == null ? null : audioRequestUs! - receivedUs;

  void audio(String status, {String? reason}) =>
      _owner.audioEvent(this, status, reason: reason);
}

/// Debug evidence only: never influences decisions or speech scheduling.
class GuidanceDiagnostics extends ChangeNotifier {
  final Stopwatch _clock = Stopwatch()..start();
  final int Function()? _readClock;
  final Duration updateInterval;
  Timer? _notification;
  int? _lastPublishedUs;
  bool _closed = false;
  String? _publishedSummary;
  int? _lastLoggedFrameId;
  int _session = 0, _nextFrameId = 0;
  int receivedFrames = 0, processedFrames = 0, droppedFrames = 0;
  int failedFrames = 0, discardedFrames = 0;
  GuidanceFrameTrace? latestFrame;
  ({String status, int atUs})? platformSpeechEvent;

  /// Set by the camera screen once the interpreter exists.
  String modelId = 'unknown', executor = 'unknown';

  /// Smoothed rate of processed frames (exponential moving average).
  double? framesPerSecond;
  int? _lastProcessedUs;

  /// Mean luma (0-255) of the latest processed frame, if reported.
  double? meanLuminance;

  GuidanceDiagnostics({
    int Function()? monotonicMicros,
    this.updateInterval = const Duration(milliseconds: 250),
  }) : _readClock = monotonicMicros;

  int get nowUs => _readClock?.call() ?? _clock.elapsedMicroseconds;

  void resetSession() {
    _session++;
    receivedFrames = processedFrames = droppedFrames = 0;
    failedFrames = discardedFrames = 0;
    latestFrame = null;
    framesPerSecond = null;
    meanLuminance = null;
    modelId = executor = 'unknown';
    _lastProcessedUs = null;
    _lastLoggedFrameId = null;
    platformSpeechEvent = null;
    _publish();
  }

  /// Counts every delivered callback, including frames rejected while busy.
  GuidanceFrameTrace? receiveFrame({String? droppedReason}) {
    if (_closed) return null;
    receivedFrames++;
    final id = ++_nextFrameId;
    if (droppedReason != null) {
      droppedFrames++;
      _publish();
      return null;
    }
    return GuidanceFrameTrace._(this, _session, id, nowUs);
  }

  void finishFrame(
    GuidanceFrameTrace frame, {
    String? error,
    bool discarded = false,
  }) {
    if (_closed || frame._session != _session || frame.completedUs != null) {
      return;
    }
    frame.completedUs = nowUs;
    frame.totalUs = frame.completedUs! - frame.receivedUs;
    if (discarded) {
      discardedFrames++;
      frame.suppressionReason = 'frame_discarded';
    } else if (error != null) {
      failedFrames++;
      frame.suppressionReason = error;
    } else {
      processedFrames++;
      final last = _lastProcessedUs;
      if (last != null && frame.completedUs! > last) {
        final instant = 1e6 / (frame.completedUs! - last);
        final previous = framesPerSecond;
        framesPerSecond = previous == null
            ? instant
            : 0.8 * previous + 0.2 * instant;
      }
      _lastProcessedUs = frame.completedUs;
    }
    latestFrame = frame;
    _logCompletedFrame(
      frame,
      discarded
          ? 'discarded'
          : error != null
          ? 'failed'
          : 'processed',
    );
    _publish();
  }

  void audioEvent(GuidanceFrameTrace frame, String status, {String? reason}) {
    if (_closed || frame._session != _session) return;
    final at = nowUs;
    if (status == 'requested') frame.audioRequestUs ??= at;
    if (reason != null) frame.suppressionReason = reason;
    frame._audio.add((status: status, atUs: at, reason: reason));
    if (frame._audio.length > 8) frame._audio.removeAt(0);
    // A late result remains on its own frame, never mutates the current frame.
    if (identical(frame, latestFrame)) _publish();
  }

  /// flutter_tts callbacks contain no utterance ID and also include confirmations.
  /// Expose them only as uncorrelated platform events, never per-frame latency.
  void platformEvent(String status) {
    if (_closed) return;
    platformSpeechEvent = (status: status, atUs: nowUs);
    if (kDebugMode) {
      debugPrint(
        'ListenVisionTts event=$status at_us=$nowUs frame=unattributed',
      );
    }
    _publish();
  }

  void _publish() {
    if (_closed) return;
    if (!hasListeners) {
      _publishedSummary = null;
      return;
    }
    final remaining =
        updateInterval.inMicroseconds -
        (nowUs - (_lastPublishedUs ?? -updateInterval.inMicroseconds));
    if (remaining <= 0) {
      _notification?.cancel();
      _notification = null;
      _lastPublishedUs = nowUs;
      _publishedSummary = _formatTelemetry();
      notifyListeners();
    } else {
      _notification ??= Timer(Duration(microseconds: remaining), () {
        _notification = null;
        if (_closed) return;
        _lastPublishedUs = nowUs;
        _publishedSummary = _formatTelemetry();
        notifyListeners();
      });
    }
  }

  /// Exactly one record for each completed frame, independent of UI refreshes,
  /// dropped-frame callbacks and global TTS events. Missing measurements are null.
  /// This is diagnostic output only; no frame history/backlog is retained.
  void _logCompletedFrame(GuidanceFrameTrace f, String outcome) {
    if (!kDebugMode || _lastLoggedFrameId == f.frameId) return;
    _lastLoggedFrameId = f.frameId;
    debugPrint(
      'ListenVisionPerf record=completed_frame timing_schema=direct_tensor_v2 '
      'frame=${f.frameId} outcome=$outcome received_us=${f.receivedUs} completed_us=${f.completedUs} '
      'prepare_us=${f.preprocessingUs} input_copy_us=${f.tensorPackingUs} '
      'invoke_us=${f.inferenceCallUs} output_view_us=${f.outputReadUs} '
      'decode_nms_us=${f.postprocessingUs} worker_total_us=${f.workerTotalUs} '
      'worker_roundtrip_us=${f.workerRoundtripUs} guidance_us=${f.guidanceUs} '
      'selection_us=${f.selectionUs} total_us=${f.totalUs} '
      'received=$receivedFrames processed=$processedFrames dropped=$droppedFrames '
      'failed=$failedFrames discarded=$discardedFrames detections=${f.detectionCount}',
    );
  }

  /// Cached as one text snapshot so parent semantic rebuilds cannot mix frames
  /// or bypass the developer-only update throttle. Never a live-region label.
  String get developerSummary => _publishedSummary ??= _formatTelemetry();

  String _formatTelemetry() {
    final frame = latestFrame;
    final selected = frame?.decision;
    final observation = selected?.observation;
    String ms(int? us) =>
        us == null ? 'unavailable' : '${(us / 1000).toStringAsFixed(2)} ms';
    final platform = platformSpeechEvent;
    return [
      'Frame: ${frame?.frameId ?? 'none'} (telemetry snapshot)',
      'The preview overlay and the diagnostic snapshot refresh independently.',
      'Received / completed (monotonic): ${ms(frame?.receivedUs)} / ${ms(frame?.completedUs)}',
      'Frames received / processed / dropped: $receivedFrames / $processedFrames / $droppedFrames',
      'Failed / discarded: $failedFrames / $discardedFrames',
      'Detections (post-NMS): ${frame?.detectionCount ?? 'unavailable'}',
      'Object: ${observation?.category ?? 'none'}',
      'Raw class: ${observation?.detection.className ?? 'none'}',
      'Confidence: ${observation == null ? 'unknown' : '${(observation.detection.confidence * 100).round()}%'}',
      'Position: ${observation == null ? 'unknown' : PositionUtils.toReadableText(observation.position)}',
      'Distance: ${observation?.distanceMeters == null ? 'unknown' : '${observation!.distanceMeters!.toStringAsFixed(2)} m'} (${observation?.distanceStatus.name ?? 'unavailable'})',
      'Proximity: ${ProximityUtils.toReadableText(observation?.proximity ?? ProximityLevel.unknown)}',
      'Risk: ${TemporalGuidanceService.riskFor(observation?.proximity ?? ProximityLevel.unknown).name}',
      'Temporal state: ${frame?.temporalState ?? 'unknown'}',
      'Navigation zone: ${selected == null ? 'unknown' : 'walkingCorridor'}; bounds ${frame?.corridorStart ?? '?'}–${frame?.corridorEnd ?? '?'}',
      'Priority: ${selected?.score ?? 'none'}',
      'Preprocessing: ${ms(frame?.preprocessingUs)}',
      'Input tensor byte copy: ${ms(frame?.tensorPackingUs)}',
      'Native invoke (excludes tensor copies): ${ms(frame?.inferenceCallUs)}',
      'Output tensor view: ${ms(frame?.outputReadUs)}',
      'Worker processing / roundtrip: ${ms(frame?.workerTotalUs)} / ${ms(frame?.workerRoundtripUs)}',
      'Postprocessing (decode/NMS): ${ms(frame?.postprocessingUs)}',
      'Guidance conversion / selection: ${ms(frame?.guidanceUs)} / ${ms(frame?.selectionUs)}',
      'Total processing (receive to processing completion): ${ms(frame?.totalUs)}',
      'Receive to audio request: ${ms(frame?.receiveToAudioRequestUs)}',
      'Sensor capture to audio request: unavailable (no capture timestamp)',
      'Audio: ${frame == null || frame.audioEvents.isEmpty ? 'not_requested' : frame.audioEvents.last.status}',
      'Suppression reason: ${frame?.suppressionReason ?? 'no_frame'}',
      'Frame audio events: ${frame == null ? 'none' : frame.audioEvents.map((e) => '${e.status}@+${ms(e.atUs - frame.receivedUs)}').join(', ')}',
      'Platform TTS (uncorrelated, includes confirmations): ${platform == null ? 'unavailable' : '${platform.status} @ ${ms(platform.atUs)}'}',
      'Per-frame speech start/completion and audible onset: unavailable',
    ].join('\n');
  }

  @override
  void dispose() {
    _closed = true;
    _notification?.cancel();
    _clock.stop();
    super.dispose();
  }

  String? _lastSelection;

  /// Pure formatting/change detection, also usable in unit tests.
  /// Acceptance is not evidence of speech start or audible completion.
  String? cycle(
    GuidanceDecision? decision, {
    required String audioAction,
    String? audioMessage,
    String? reason,
    int? frameId,
  }) {
    // Accept old callers without emitting the misleading legacy status.
    if (audioAction == 'spoken') audioAction = 'request_accepted';
    final observation = decision?.observation;
    final key = observation == null
        ? 'none/$reason'
        : '${observation.category}/${observation.position.name}/'
              '${observation.proximity.name}/${decision!.score}/$reason';
    if (key == _lastSelection && audioAction != 'request_accepted') return null;
    _lastSelection = key;
    if (decision == null) {
      return 'ListenVision Guidance Cycle\n'
          '${frameId == null ? '' : 'Frame ID: $frameId\n'}'
          'Detected: none\nSelected: no\n'
          'Audio message: none\nAudio action: suppressed\n'
          'Suppression reason: ${reason ?? 'none'}';
    }
    final current = decision.observation;
    return 'ListenVision Guidance Cycle\n'
        '${frameId == null ? '' : 'Frame ID: $frameId\n'}'
        'Detected: ${current.category}\n'
        'Raw detector class: ${current.detection.className}\n'
        'ListenVision category: ${current.category}\n'
        'Confidence: ${(current.detection.confidence * 100).round()}%\n'
        'Position: ${PositionUtils.toReadableText(current.position)}\n'
        'Distance: ${current.distanceMeters == null ? 'unknown' : '${current.distanceMeters!.toStringAsFixed(2)} m'}\n'
        'Proximity: ${ProximityUtils.toReadableText(current.proximity)}\n'
        'Priority score: ${decision.score}\nSelected: yes\n'
        'Audio message: ${audioMessage == null ? 'none' : '"$audioMessage"'}\n'
        'Audio action: $audioAction\n'
        'Suppression reason: ${reason ?? 'none'}';
  }

  void report(
    GuidanceDecision? decision, {
    required String audioAction,
    String? audioMessage,
    String? reason,
    int? frameId,
  }) {
    if (!kDebugMode) return;
    final output = cycle(
      decision,
      audioAction: audioAction,
      audioMessage: audioMessage,
      reason: reason,
      frameId: frameId,
    );
    if (output != null) debugPrint(output);
  }
}
