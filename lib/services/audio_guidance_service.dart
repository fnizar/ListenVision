import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import '../models/guidance_decision.dart';
import '../utils/position_utils.dart';
import '../utils/proximity_utils.dart';
import 'guidance_diagnostics.dart';

/// Injectable platform boundary; tests need no physical TTS engine.
abstract class GuidanceSpeechEngine {
  Future<void> initialize();
  Future<void> speak(String message);
  Future<void> stop();
}

class FlutterGuidanceSpeechEngine implements GuidanceSpeechEngine {
  final FlutterTts _tts = FlutterTts();
  @override
  Future<void> initialize() async {
    if (!await _tts.isLanguageAvailable('en-US')) {
      throw StateError('English TTS is unavailable.');
    }
    await _tts.setLanguage('en-US');
    await _tts.setSpeechRate(0.5);
    await _tts.setVolume(1.0);
    // Await platform acceptance, not utterance completion, so urgent changes
    // can interrupt. Each accepted replacement is preceded by stop().
    await _tts.awaitSpeakCompletion(false);
  }

  @override
  Future<void> speak(String message) async {
    if (await _tts.speak(message) != 1) {
      throw StateError('TTS rejected the warning.');
    }
  }

  @override
  Future<void> stop() async {
    await _tts.stop();
  }
}

/// Pure message/cooldown policy. Class, position or proximity changes bypass
/// the identical-warning cooldown, including escalation to very close.
class AudioGuidancePolicy {
  final Duration cooldown;
  String? _lastMessage;
  DateTime? _lastSpokenAt;
  AudioGuidancePolicy({this.cooldown = const Duration(seconds: 3)});

  String messageFor(GuidanceDecision decision) {
    final observation = decision.observation;
    final label = observation.detection.className == 'dining table'
        ? 'table'
        : observation.detection.className.trim();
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
    if (message == _lastMessage &&
        _lastSpokenAt != null &&
        now.difference(_lastSpokenAt!) < cooldown) {
      return null;
    }
    _lastMessage = message;
    _lastSpokenAt = now;
    return message;
  }

  void reset() {
    _lastMessage = null;
    _lastSpokenAt = null;
  }
}

/// Only the latest selected decision is retained while platform calls run.
/// Speech never blocks inference and stale warnings cannot form a FIFO queue.
class AudioGuidanceService {
  final GuidanceSpeechEngine _engine;
  final AudioGuidancePolicy _policy;
  final DateTime Function() _now;
  final GuidanceDiagnostics? diagnostics;
  Future<void>? _initialization;
  GuidanceDecision? _pending;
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
  }) : _engine = engine ?? FlutterGuidanceSpeechEngine(),
       _policy = policy ?? AudioGuidancePolicy(),
       _now = now ?? DateTime.now;

  void submit(GuidanceDecision? decision) {
    if (_paused || _disposed || _failed) return;
    if (decision == null && _pending == null && !_hasPending) return;
    _pending = decision;
    _hasPending = true;
    _generation++;
    if (!_busy) unawaited(_drain());
  }

  Future<void> _drain() async {
    _busy = true;
    try {
      await (_initialization ??= _engine.initialize());
      while (_hasPending && !_paused && !_disposed) {
        final decision = _pending;
        final generation = _generation;
        _hasPending = false;
        if (decision == null) {
          await _engine.stop();
          continue;
        }
        final message = _policy.request(decision, _now());
        if (message == null) {
          diagnostics?.report(
            decision,
            audioAction: 'suppressed',
            audioMessage: _policy.messageFor(decision),
          );
          continue;
        }
        await _engine.stop();
        if (_paused || _disposed || generation != _generation) {
          _policy.reset();
          continue;
        }
        await _engine.speak(message);
        if (_paused || _disposed) await _engine.stop();
        if (kDebugMode) debugPrint('Audio Guidance:\n"$message"');
        diagnostics?.report(
          decision,
          audioAction: 'spoken',
          audioMessage: message,
        );
      }
    } catch (error) {
      _failed = true;
      _hasPending = false;
      if (kDebugMode) debugPrint('Audio guidance unavailable: $error');
    } finally {
      _busy = false;
    }
  }

  Future<void> pause() async {
    _paused = true;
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
