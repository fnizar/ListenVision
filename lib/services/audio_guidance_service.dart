import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import '../models/guidance_decision.dart';
import '../models/audio_settings.dart';
import '../models/obstacle_category.dart';
import '../utils/position_utils.dart';
import '../utils/proximity_utils.dart';
import 'guidance_diagnostics.dart';

/// Injectable platform boundary; tests need no physical TTS engine.
abstract class GuidanceSpeechEngine {
  Future<void> initialize();
  Future<void> speak(String message);
  Future<void> stop();
}

/// Optional settings/confirmation boundary; existing test engines need no change.
abstract class ConfigurableGuidanceSpeechEngine {
  Future<void> configure(AudioSettings settings);
  Future<void> confirm(String message);
}

class FlutterGuidanceSpeechEngine
    implements GuidanceSpeechEngine, ConfigurableGuidanceSpeechEngine {
  final FlutterTts _tts = FlutterTts();
  final void Function(String)? onEvent;
  FlutterGuidanceSpeechEngine({this.onEvent});
  AudioSettings _settings = AudioSettings();
  bool _initialized = false;
  int _stopGeneration = 0;
  @override
  Future<void> initialize() async {
    // These callbacks carry no utterance IDs: report global events only.
    _tts.setStartHandler(() => onEvent?.call('speech_started'));
    _tts.setCompletionHandler(() => onEvent?.call('speech_completed'));
    _tts.setCancelHandler(() => onEvent?.call('speech_cancelled'));
    _tts.setErrorHandler((_) => onEvent?.call('speech_failed'));
    // Android initialises the system-selected engine and voice. Keep that
    // selection instead of resetting it to the default voice for en-US.
    if (defaultTargetPlatform != TargetPlatform.android) {
      if (!await _tts.isLanguageAvailable('en-US')) {
        throw StateError('English TTS is unavailable.');
      }
      await _tts.setLanguage('en-US');
    }
    await _tts.setSpeechRate(_settings.speechRate);
    await _tts.setVolume(1.0);
    // Await platform acceptance, not utterance completion, so urgent changes
    // can interrupt. Each accepted replacement is preceded by stop().
    await _tts.awaitSpeakCompletion(false);
    _initialized = true;
    await configure(_settings);
  }

  @override
  Future<void> configure(AudioSettings settings) async {
    _settings = settings;
    if (_initialized) await _tts.setSpeechRate(settings.speechRate);
  }

  @override
  Future<void> confirm(String message) async {
    // Control confirmations finish before warning delivery resumes. The warning
    // path continues to await acceptance only, preserving urgent interruptions.
    final generation = _stopGeneration;
    await _tts.awaitSpeakCompletion(true);
    try {
      if (generation != _stopGeneration) return;
      await speak(message);
    } finally {
      await _tts.awaitSpeakCompletion(false);
    }
  }

  @override
  Future<void> speak(String message) async {
    if (await _tts.speak(message) != 1) {
      throw StateError('TTS rejected the warning.');
    }
  }

  @override
  Future<void> stop() async {
    _stopGeneration++;
    await _tts.stop();
  }
}

/// Pure message/cooldown policy.
///
/// [cooldown] suppresses repeating the identical warning. [minInterval] is a
/// separate floor that applies only when the selected *category* changes —
/// a blind user needs a gap to process one obstacle's warning before a
/// different obstacle's starts, otherwise flicker between similar-priority
/// detections "bombards" them with speech. Updates about the same category
/// (its proximity or position changing) are never held by this floor, since
/// that is live tracking information about the one obstacle already being
/// read out. A genuinely more urgent decision (closer proximity band, or
/// the same band with a higher-severity category) always interrupts the
/// floor immediately: safety escalation is never delayed.
class AudioGuidancePolicy {
  final Duration cooldown;
  final Duration minInterval;
  String? _lastMessage;
  DateTime? _lastSpokenAt;
  String? _lastCategory;
  ProximityLevel? _lastProximity;
  int? _lastSeverity;
  AudioGuidancePolicy({
    this.cooldown = const Duration(seconds: 3),
    this.minInterval = const Duration(seconds: 2),
  });

  static int _proximityTier(ProximityLevel level) => switch (level) {
    ProximityLevel.veryClose => 3,
    ProximityLevel.nearby => 2,
    ProximityLevel.far => 1,
    ProximityLevel.unknown => 0,
  };

  bool _isEscalation(GuidanceDecision decision) {
    if (_lastSpokenAt == null || _lastProximity == null) return true;
    final tier = _proximityTier(decision.observation.proximity);
    final lastTier = _proximityTier(_lastProximity!);
    if (tier != lastTier) return tier > lastTier;
    final severity = ObstacleCategory.severity[decision.observation.category] ?? 0;
    return severity > (_lastSeverity ?? 0);
  }

  String messageFor(GuidanceDecision decision) {
    final observation = decision.observation;
    final label = observation.category ?? '';
    if (label.isEmpty) return '';
    final object = '${label[0].toUpperCase()}${label.substring(1)}';
    final location = PositionUtils.toReadableText(observation.position);
    final proximity = observation.proximity == ProximityLevel.unknown
        ? ''
        : ', ${ProximityUtils.toReadableText(observation.proximity)}';
    return '$object $location$proximity';
  }

  String? request(GuidanceDecision? decision, DateTime now) {
    if (decision == null) return null;
    final message = messageFor(decision);
    if (message.isEmpty) return null;
    final category = decision.observation.category;
    final sameMessage = message == _lastMessage;
    final sameCategory = category == _lastCategory;
    final elapsed = _lastSpokenAt == null ? null : now.difference(_lastSpokenAt!);
    if (sameMessage && elapsed != null && elapsed < cooldown) {
      return null;
    }
    if (!sameCategory &&
        elapsed != null &&
        elapsed < minInterval &&
        !_isEscalation(decision)) {
      return null;
    }
    _lastMessage = message;
    _lastSpokenAt = now;
    _lastCategory = category;
    _lastProximity = decision.observation.proximity;
    _lastSeverity = ObstacleCategory.severity[category] ?? 0;
    return message;
  }

  void reset() {
    _lastMessage = null;
    _lastSpokenAt = null;
    _lastCategory = null;
    _lastProximity = null;
    _lastSeverity = null;
  }
}

/// Only the latest selected decision is retained while platform calls run.
/// Speech never blocks inference and stale warnings cannot form a FIFO queue.
class AudioGuidanceService {
  final GuidanceSpeechEngine _engine;
  final AudioGuidancePolicy _policy;
  final DateTime Function() _now;
  final GuidanceDiagnostics? diagnostics;
  final void Function()? onUnavailable;
  AudioSettings _settings = AudioSettings();
  Future<void>? _drainTask;
  Future<void>? _initialization;
  GuidanceDecision? _pending;
  GuidanceFrameTrace? _pendingFrame;
  bool _hasPending = false;
  bool _busy = false;
  bool _paused = false;
  bool _disposed = false;
  bool _failed = false;
  int _generation = 0;

  AudioGuidanceService({
    GuidanceSpeechEngine? engine,
    AudioGuidancePolicy? policy,
    DateTime Function()? now,
    this.diagnostics,
    this.onUnavailable,
  }) : _engine =
           engine ??
           FlutterGuidanceSpeechEngine(onEvent: diagnostics?.platformEvent),
       _policy = policy ?? AudioGuidancePolicy(),
       _now = now ?? DateTime.now;

  void submit(GuidanceDecision? decision, {GuidanceFrameTrace? frame}) {
    if (_paused || _disposed || _failed || !_settings.speechEnabled) {
      frame?.audio(
        'suppressed',
        reason: _disposed
            ? 'audio_disposed'
            : _failed
            ? 'audio_failed'
            : !_settings.speechEnabled
            ? 'speech_muted'
            : 'audio_paused',
      );
      return;
    }
    if (decision == null && _pending == null && !_hasPending) return;
    if (_hasPending) _pendingFrame?.audio('superseded', reason: 'newer_frame');
    _pending = decision;
    _pendingFrame = frame;
    if (decision != null) frame?.audio('requested');
    _hasPending = true;
    _generation++;
    if (!_busy) {
      _drainTask = _drain();
      unawaited(_drainTask!);
    }
  }

  Future<void> _drain() async {
    _busy = true;
    GuidanceFrameTrace? activeFrame;
    try {
      await (_initialization ??= _engine.initialize());
      while (_hasPending && !_paused && !_disposed && _settings.speechEnabled) {
        final decision = _pending;
        activeFrame = _pendingFrame;
        final generation = _generation;
        _hasPending = false;
        if (decision == null) {
          await _engine.stop();
          continue;
        }
        final message = _policy.request(decision, _now());
        if (message == null) {
          activeFrame?.audio('suppressed', reason: 'cooldown');
          diagnostics?.report(
            decision,
            audioAction: 'suppressed',
            audioMessage: _policy.messageFor(decision),
            reason: 'cooldown',
            frameId: activeFrame?.frameId,
          );
          continue;
        }
        await _engine.stop();
        if (_paused ||
            _disposed ||
            !_settings.speechEnabled ||
            generation != _generation) {
          activeFrame?.audio(
            'superseded',
            reason: 'request_invalidated_before_speak',
          );
          _policy.reset();
          continue;
        }
        activeFrame?.audio('speak_invoked');
        await _engine.speak(message);
        activeFrame?.audio('request_accepted');
        if (_paused || _disposed || !_settings.speechEnabled) {
          activeFrame?.audio(
            'cancel_requested',
            reason: 'audio_state_changed_after_acceptance',
          );
          await _engine.stop();
        }
        if (kDebugMode) debugPrint('Audio Guidance:\n"$message"');
        diagnostics?.report(
          decision,
          audioAction: 'request_accepted',
          frameId: activeFrame?.frameId,
          audioMessage: message,
        );
      }
    } catch (error) {
      (activeFrame ?? _pendingFrame)?.audio(
        'failed',
        reason: 'speech_engine_error',
      );
      _failed = true;
      _hasPending = false;
      onUnavailable?.call();
      if (kDebugMode) debugPrint('Audio guidance unavailable: $error');
    } finally {
      _busy = false;
    }
  }

  /// Muting clears pending requests immediately without changing cooldown rules.
  Future<void> updateSettings(AudioSettings settings) async {
    _settings = settings;
    if (!settings.speechEnabled) {
      _pendingFrame?.audio('suppressed', reason: 'speech_muted');
      _pendingFrame = null;
      _pending = null;
      _hasPending = false;
      _generation++;
      try {
        await _engine.stop();
      } catch (_) {
        onUnavailable?.call();
      }
    }
    final engine = _engine;
    if (engine is ConfigurableGuidanceSpeechEngine) {
      try {
        await (engine as ConfigurableGuidanceSpeechEngine).configure(settings);
      } catch (_) {
        onUnavailable?.call();
      }
    }
  }

  /// Wait until any accepted/in-flight warning is quiet before microphone use.
  Future<void> quiet() async {
    await pause();
    await _drainTask;
  }

  Future<void> announceConfirmation(
    String message, {
    bool Function()? shouldSpeak,
  }) async {
    await quiet();
    if (!_settings.speechEnabled || _disposed || _failed) return;
    try {
      await (_initialization ??= _engine.initialize());
      if (_disposed ||
          !_settings.speechEnabled ||
          !(shouldSpeak?.call() ?? true)) {
        return;
      }
      final engine = _engine;
      if (engine is ConfigurableGuidanceSpeechEngine) {
        await (engine as ConfigurableGuidanceSpeechEngine)
            .confirm(message)
            .timeout(const Duration(seconds: 5));
      } else {
        await engine.speak(message);
      }
    } catch (_) {
      await _engine.stop().catchError((Object _) {});
      // Stop, mute, backgrounding or microphone use deliberately interrupt a
      // confirmation; cancellation is not a speech-engine failure.
      if (!_disposed &&
          _settings.speechEnabled &&
          (shouldSpeak?.call() ?? true)) {
        onUnavailable?.call();
      }
    }
  }

  Future<void> pause() async {
    _paused = true;
    if (_hasPending) _pendingFrame?.audio('suppressed', reason: 'audio_paused');
    _pendingFrame = null;
    _pending = null;
    _hasPending = false;
    _generation++;
    _policy.reset();
    try {
      await _engine.stop();
    } catch (error) {
      if (kDebugMode) debugPrint('Audio stop failed: $error');
    }
  }

  void resume() {
    if (!_disposed) _paused = false;
  }

  Future<void> dispose() async {
    _disposed = true;
    await pause();
  }
}
