import 'dart:async';
import 'package:flutter/foundation.dart';
import '../models/audio_settings.dart';
import '../models/guidance_decision.dart';
import '../models/obstacle_observation.dart';
import '../services/audio_guidance_service.dart';
import '../services/guidance_diagnostics.dart';
import '../services/haptic_warning_service.dart';
import '../services/navigation_zone_service.dart';
import '../services/tiered_priority_service.dart';
import '../services/voice_command_service.dart';
import '../services/temporal_guidance_service.dart';
import '../utils/position_utils.dart';
import '../utils/proximity_utils.dart';

enum GuidanceState { ready, cameraActive, guidanceActive, stopped, error }

/// Application controls and presentation state only. The existing camera
/// component owns frames/inference; this controller selects corridor-eligible warnings.
class GuidanceController extends ChangeNotifier {
  final diagnostics = GuidanceDiagnostics();
  late final AudioGuidanceService _audio;
  final HapticWarningService _haptics;
  final _messages = AudioGuidancePolicy();
  final _temporal = TemporalGuidanceService();
  final _navigation = NavigationZoneService();
  /// Obstacle selection rule. The app uses the tiered proposal rule; tests and
  /// offline comparisons can inject the additive rule.
  final PriorityPolicy priorityPolicy;
  AudioSettings audioSettings = AudioSettings();
  GuidanceState state = GuidanceState.ready;
  GuidanceDecision? decision;
  bool cameraRequested = false;
  bool stopping = false;
  bool _cameraMounted = false;
  bool _foreground = true;
  bool _listening = false;
  bool _closed = false;
  bool _confirming = false;
  bool _startConfirmationPending = false;
  Future<void>? _confirmation;
  Completer<void>? _release;
  String? errorMessage;
  String? audioIssue;
  String temporalStateText = 'unknown';
  String _startConfirmationMessage = 'Guidance started';
  String? _latestGuidanceMessage;

  GuidanceController({
    AudioGuidanceService? audio,
    HapticWarningService? haptics,
    this.priorityPolicy = const AdditivePriorityPolicy(),
  }) : _haptics = haptics ?? HapticWarningService() {
    _audio =
        audio ??
        AudioGuidanceService(
          diagnostics: diagnostics,
          onUnavailable: () {
            if (_closed) return;
            audioIssue =
                'Speech unavailable. The guidance summary and manual controls remain available.';
            notifyListeners();
          },
        );
  }

  String get stateText => switch (state) {
    GuidanceState.ready => 'Ready',
    GuidanceState.cameraActive => 'Camera active',
    GuidanceState.guidanceActive => 'Guidance active',
    GuidanceState.stopped => 'Stopped',
    GuidanceState.error => 'Error',
  };
  String get stateDescription => !_foreground && cameraRequested
      ? 'Guidance paused while the app is in the background.'
      : stopping
      ? 'Stopping camera and guidance.'
      : errorMessage ??
            (cameraRequested && state == GuidanceState.ready
                ? 'Starting camera.'
                : stateText);
  String get obstacleText => decision?.observation.category ?? 'None';
  String get positionText => decision == null
      ? 'Unknown'
      : PositionUtils.toReadableText(decision!.observation.position);
  String get proximityText => decision == null
      ? 'Unknown'
      : ProximityUtils.toReadableText(decision!.observation.proximity);
  String get guidanceText => decision == null
      ? 'No current obstacle warning.'
      : _messages.messageFor(decision!);
  bool get hapticEnabled => _haptics.enabled;

  void start({String confirmationMessage = 'Guidance started'}) {
    if (_closed || cameraRequested || stopping || !_foreground) return;
    diagnostics.resetSession();
    cameraRequested = true;
    _startConfirmationMessage = confirmationMessage;
    _latestGuidanceMessage = null;
    state = GuidanceState.ready;
    errorMessage = null;
    decision = null;
    _startConfirmationPending = false;
    _haptics.reset();
    _temporal.reset();
    notifyListeners();
  }

  /// Registered by the camera component, so rapid start/stop before mounting
  /// does not wait for a release callback that can never arrive.
  void cameraMounted() {
    _cameraMounted = true;
    _release = Completer<void>();
  }

  Future<void> cameraReady() async {
    if (_closed || !cameraRequested) return;
    state = GuidanceState.cameraActive;
    _startConfirmationPending = true;
    notifyListeners();
    await _confirmStartIfReady();
  }

  Future<void> _confirmStartIfReady() async {
    if (!_startConfirmationPending ||
        _closed ||
        !cameraRequested ||
        !_foreground ||
        _listening ||
        _confirming ||
        state == GuidanceState.error) {
      return;
    }
    _startConfirmationPending = false;
    _confirming = true;
    _confirmation = _audio.announceConfirmation(
      _startConfirmationMessage,
      shouldSpeak: () =>
          !_closed && cameraRequested && _foreground && !_listening,
    );
    await _confirmation;
    _confirming = false;
    _resumeAudio();
  }

  GuidanceDecision? acceptDecision(
    GuidanceDecision? current, {
    required ObstacleObservationBatch batch,
    GuidanceFrameTrace? frame,
    int? guidanceStartedUs,
  }) {
    if (_closed ||
        !cameraRequested ||
        !_foreground ||
        state == GuidanceState.error) {
      frame?.audio('suppressed', reason: 'guidance_inactive');
      return null;
    }
    final selectionStarted = diagnostics.nowUs;
    final previous = guidanceText;
    final previousState = state;
    final previousTemporalState = temporalStateText;
    final navigation = _navigation.analyze(batch);
    final eligible = navigation
        .where((context) => context.relevance == NavigationRelevance.high)
        .map((context) => context.observation)
        .toList();
    final selected = priorityPolicy.selectPriority(eligible);
    // Preserve a supplied valid winner's identity for existing consumers. An
    // off-corridor winner can no longer mask an eligible lower-scoring object.
    current =
        selected != null &&
            identical(selected.observation, current?.observation) &&
            selected.score == current?.score
        ? current
        : selected;
    decision = current;
    state = GuidanceState.guidanceActive;
    final approval = _temporal.evaluate(batch, current);
    temporalStateText = approval.movement.name;
    if (frame != null) {
      frame.decision = current;
      frame.corridorStart = _navigation.corridorStart;
      frame.corridorEnd = _navigation.corridorEnd;
      frame.temporalState = temporalStateText;
      frame.selectionUs = diagnostics.nowUs - selectionStarted;
      frame.guidanceUs =
          diagnostics.nowUs - (guidanceStartedUs ?? selectionStarted);
      frame.suppressionReason = current == null
          ? 'no_eligible_obstacle'
          : !approval.allowAudio
          ? 'temporal_moving_away'
          : _listening
          ? 'microphone_active'
          : _confirming
          ? 'control_confirmation'
          : 'none';
      if (frame.suppressionReason != 'none') {
        frame.audio('suppressed', reason: frame.suppressionReason);
      }
    }
    if (!_listening && !_confirming) {
      // A null approval cancels pending stale warnings; it does not invent a
      // replacement message or modify the audio service's cooldown policy.
      // Side observations remain available to priority and temporal reasoning.
      // Corridor entry makes the selected obstacle eligible without changing
      // either the temporal rules or the existing speech cooldown.
      final approved = approval.approvedDecision;
      // Retain only the latest approved phrase for an explicit Repeat command.
      // This is not tracking, risk calculation, or speech delivery history.
      if (approved != null) {
        _latestGuidanceMessage = _messages.messageFor(approved);
      }
      _audio.submit(approved, frame: frame);
      _haptics.submit(current);
    }
    // Rebuild/announce only semantic summary changes, never confidence jitter.
    if (previous != guidanceText ||
        previousState != state ||
        previousTemporalState != temporalStateText) {
      notifyListeners();
    }
    return current;
  }

  Future<void> stop() async {
    if (_closed || stopping || !cameraRequested) return;
    stopping = true;
    cameraRequested = false;
    _startConfirmationPending = false;
    decision = null;
    state = GuidanceState.stopped;
    _latestGuidanceMessage = null;
    _temporal.reset();
    errorMessage = null;
    notifyListeners(); // Removes camera; release waits for its in-flight frame.
    await _audio.quiet();
    await _confirmation;
    if (_cameraMounted) await _release?.future;
    if (_closed) return;
    _haptics.reset();
    if (_foreground && !_listening) {
      await _audio.announceConfirmation(
        'Guidance stopped',
        shouldSpeak: () => !_closed && _foreground && !_listening,
      );
    }
    if (_closed) return;
    stopping = false;
    notifyListeners();
  }

  void cameraReleased() {
    _cameraMounted = false;
    if (!(_release?.isCompleted ?? true)) _release!.complete();
  }

  void reportCameraError() {
    if (_closed || !cameraRequested) return;
    state = GuidanceState.error;
    errorMessage =
        'Camera guidance is unavailable. Check camera permission, then stop and try again.';
    decision = null;
    _latestGuidanceMessage = null;
    unawaited(_audio.pause());
    _temporal.reset();
    notifyListeners();
  }

  Future<void> handleCommand(VoiceCommand command) async {
    switch (command) {
      case VoiceCommand.startGuidance:
        start(confirmationMessage: 'Starting guidance.');
      case VoiceCommand.stopGuidance:
        await stop();
      case VoiceCommand.openSettings:
        await stop();
        await announceSetting('Settings opened.');
      case VoiceCommand.repeat:
        await repeatLatestGuidance();
    }
  }

  /// User-requested playback uses the existing control-confirmation boundary.
  /// Frame-based warning generation and its cooldown policy are unchanged.
  Future<void> repeatLatestGuidance() => announceVoiceFeedback(
    _latestGuidanceMessage ?? 'No guidance message to repeat.',
  );

  /// Safety alerts raised during guidance (low light, stalled camera). Uses the
  /// confirmation path, which pauses and then resumes obstacle speech.
  Future<void> announceGuidanceAlert(String message) {
    if (!cameraRequested) return Future.value();
    return announceVoiceFeedback(message, shouldSpeak: () => cameraRequested);
  }

  /// Voice controls use the existing confirmation path while the mic is closed.
  Future<void> announceVoiceFeedback(
    String message, {
    bool Function()? shouldSpeak,
  }) async {
    if (_closed || !_foreground || _listening || _confirming || stopping) {
      return;
    }
    _confirming = true;
    _confirmation = _audio.announceConfirmation(
      message,
      shouldSpeak: () =>
          !_closed &&
          _foreground &&
          !_listening &&
          !stopping &&
          (shouldSpeak?.call() ?? true),
    );
    try {
      await _confirmation;
    } finally {
      _confirming = false;
      _resumeAudio();
    }
  }

  Future<void> setVoiceListening(bool listening) async {
    if (_closed) return;
    _listening = listening;
    if (listening) {
      await _audio.quiet();
      await _confirmation;
    } else {
      _resumeAudio();
    }
  }

  void setForeground(bool foreground) {
    if (_closed || _foreground == foreground) return;
    _foreground = foreground;
    if (!foreground) {
      decision = null;
      _latestGuidanceMessage = null;
      _temporal.reset();
      unawaited(_audio.pause());
    } else {
      _resumeAudio();
    }
    notifyListeners();
  }

  void _resumeAudio() {
    if (_startConfirmationPending) {
      unawaited(_confirmStartIfReady());
      return;
    }
    if (!_closed &&
        cameraRequested &&
        _foreground &&
        !_listening &&
        !_confirming &&
        state != GuidanceState.error) {
      _audio.resume();
    }
  }

  Future<void> updateAudioSettings(AudioSettings settings) async {
    if (_closed) return;
    audioSettings = settings;
    notifyListeners();
    await _audio.updateSettings(settings);
  }

  void setHapticEnabled(bool enabled) {
    _haptics.enabled = enabled;
    _haptics.reset();
    notifyListeners();
  }

  /// Finish any setup speech before the tutorial acquires its narrator.
  Future<void> quietSetupSpeech() async {
    if (_closed || cameraRequested) return;
    await _audio.quiet();
    await _confirmation;
  }

  /// Setup-screen feedback uses the existing confirmation path, never the
  /// obstacle warning policy. Muted speech remains muted.
  Future<void> announceSetting(
    String message, {
    bool Function()? shouldSpeak,
  }) async {
    if (_closed || cameraRequested || !_foreground || _listening) return;
    _confirmation = _audio.announceConfirmation(
      message,
      shouldSpeak: () =>
          !_closed &&
          !cameraRequested &&
          _foreground &&
          !_listening &&
          (shouldSpeak?.call() ?? true),
    );
    await _confirmation;
  }

  @override
  void dispose() {
    _closed = true;
    unawaited(_audio.dispose());
    diagnostics.dispose();
    super.dispose();
  }
}
