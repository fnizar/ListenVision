import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/tutorial_service.dart';
import '../services/voice_command_service.dart';
import '../theme/listenvision_theme.dart';
import '../widgets/product_ui.dart';

const _stages = [
  (
    title: 'Welcome to ListenVision',
    text:
        'ListenVision uses your rear camera to give spoken obstacle warnings. You can learn the controls in four short steps.',
  ),
  (
    title: 'Use your voice',
    text:
        'Select Voice commands. In this tutorial, say Skip, Continue, or Replay. In the app, say Start guidance, Stop guidance, Open settings, or Repeat.',
  ),
  (
    title: 'Hold the rear camera forward',
    text:
        'Hold your phone upright, with the rear camera facing the way you walk. The camera can miss obstacles. Keep using your cane, guide dog, or other mobility aid.',
  ),
  (
    title: 'You’re ready to begin',
    text:
        'The camera stays off until you select Start Guidance. You can replay this tutorial from Help and commands.',
  ),
];

class TutorialScreen extends StatefulWidget {
  const TutorialScreen({
    super.key,
    required this.narrator,
    required this.recognizer,
    required this.narrationEnabled,
    required this.voiceEnabled,
  });

  final TutorialNarrator narrator;
  final VoiceRecognitionEngine recognizer;
  final bool narrationEnabled, voiceEnabled;

  @override
  State<TutorialScreen> createState() => _TutorialScreenState();
}

class _TutorialScreenState extends State<TutorialScreen>
    with WidgetsBindingObserver {
  final _contentScroll = ScrollController();
  Future<void> _handoff = Future<void>.value();
  int _step = 0, _generation = 0;
  bool _speechIssued = false, _microphoneIssued = false;
  bool _preparingSpeech = false, _speaking = false, _voiceTurn = false;
  bool _exiting = false;
  String _status = '';

  String get _stageText => _step == 1 && !widget.voiceEnabled
      ? 'Voice commands are off. You can turn them on in Settings. Use the tutorial buttons to continue.'
      : _stages[_step].text;

  bool get _lastStage => _step == _stages.length - 1;
  bool _current(int generation) => mounted && generation == _generation;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (!widget.narrationEnabled) {
      _status = 'Narration is off. Follow the steps on screen or use TalkBack.';
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_exiting && _generation == 0) unawaited(_replay());
      });
    }
  }

  Future<bool> _releaseInputs() async {
    var microphoneQuiet = true;
    if (_microphoneIssued) {
      try {
        await widget.recognizer.cancel();
        _microphoneIssued = false;
      } catch (_) {
        microphoneQuiet = false;
      }
    }
    var speechQuiet = true;
    if (_speechIssued) {
      try {
        speechQuiet = await widget.narrator.stop();
        if (speechQuiet) _speechIssued = false;
      } catch (_) {
        speechQuiet = false;
      }
    }
    return microphoneQuiet && speechQuiet;
  }

  // Holds the lock only for cancellation and hand-off. A pending recognizer
  // result or utterance must never hold up Skip, Pause, or Android Back.
  Future<void> _replaceInput(void Function(int, bool) next) {
    final generation = ++_generation;
    return _handoff = _handoff.then((_) async {
      if (!_current(generation)) return;
      final quiet = await _releaseInputs();
      if (!_current(generation)) return;
      setState(() {
        _preparingSpeech = false;
        _speaking = false;
        _voiceTurn = false;
      });
      next(generation, quiet);
    });
  }

  void _startNarration(int generation, bool quiet) {
    if (!quiet) {
      setState(
        () => _status =
            'Audio could not be released. Use the tutorial buttons or TalkBack.',
      );
      return;
    }
    setState(() {
      _preparingSpeech = true;
      _status = 'Preparing narration';
    });
    _speechIssued = true;
    unawaited(_narrate(generation, _stageText));
  }

  Future<void> _narrate(int generation, String text) async {
    var completed = false;
    try {
      completed = await widget.narrator.speak(
        text,
        onStarted: () {
          if (!_current(generation)) return;
          setState(() {
            _preparingSpeech = false;
            _speaking = true;
            _status = 'Narrating step ${_step + 1}';
          });
        },
      );
    } catch (_) {
      // Buttons and TalkBack work even if the native speech engine is missing.
    }
    if (!_current(generation)) return;
    setState(() {
      _preparingSpeech = false;
      _speaking = false;
      _status = completed
          ? 'Narration finished'
          : 'Narration unavailable. Follow the steps on screen or use TalkBack.';
    });
  }

  Future<void> _replay() => _replaceInput(_startNarration);

  Future<void> _pause() => _replaceInput((_, quiet) {
    setState(
      () => _status = quiet
          ? 'Narration paused. Replay restarts this step.'
          : 'Audio could not be released.',
    );
  });

  Future<void> _advance() {
    if (_lastStage) return _end(TutorialOutcome.completed);
    return _replaceInput((generation, quiet) {
      if (_contentScroll.hasClients) _contentScroll.jumpTo(0);
      setState(() {
        _step++;
        _status = '';
      });
      if (widget.narrationEnabled) _startNarration(generation, quiet);
    });
  }

  Future<void> _end(TutorialOutcome? outcome) {
    if (_exiting) return Future<void>.value();
    setState(() => _exiting = true);
    return _replaceInput((_, _) => Navigator.of(context).pop(outcome));
  }

  Future<void> _toggleVoice() {
    if (_voiceTurn) {
      return _replaceInput((_, quiet) {
        setState(
          () => _status = quiet
              ? 'Voice command cancelled'
              : 'Could not close recognition.',
        );
      });
    }
    return _replaceInput((generation, quiet) {
      if (!quiet) {
        setState(
          () =>
              _status = 'Could not quiet the audio. Use the tutorial buttons.',
        );
        return;
      }
      _microphoneIssued = true;
      setState(() {
        _voiceTurn = true;
        _status =
            'When Android starts listening, say Skip, Continue, or Replay.';
      });
      unawaited(_recognize(generation));
    });
  }

  Future<void> _recognize(int generation) async {
    TutorialCommand? command;
    var failure =
        'Command not recognised. Use the tutorial buttons or try again.';
    try {
      final transcript = await widget.recognizer.listen();
      if (transcript != null) command = parseTutorialCommand(transcript);
    } on PlatformException catch (error) {
      failure = error.code == 'microphone_denied'
          ? 'Microphone permission denied. Use the tutorial buttons to continue.'
          : 'Voice recognition unavailable. Use the tutorial buttons to continue.';
    } catch (_) {
      failure =
          'Voice recognition unavailable. Use the tutorial buttons to continue.';
    }
    if (!_current(generation) || _exiting) return;
    switch (command) {
      case TutorialCommand.skip:
        await _end(TutorialOutcome.skipped);
      case TutorialCommand.continueTutorial:
        await _advance();
      case TutorialCommand.replay:
        await _replay();
      case null:
        await _replaceInput((_, _) => setState(() => _status = failure));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_exiting &&
        (state == AppLifecycleState.paused ||
            state == AppLifecycleState.hidden ||
            state == AppLifecycleState.detached)) {
      unawaited(_pause());
    }
  }

  @override
  void dispose() {
    _contentScroll.dispose();
    ++_generation;
    WidgetsBinding.instance.removeObserver(this);
    unawaited(
      _handoff.then((_) async {
        await _releaseInputs();
        widget.narrator.dispose();
      }),
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final stage = _stages[_step];
    final progress = 'Step ${_step + 1} of ${_stages.length}';
    final theme = Theme.of(context);
    final disabled = _exiting;
    return PopScope<TutorialOutcome>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_end(null));
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ProductScrollView(
                  controller: _contentScroll,
                  padding: const EdgeInsets.fromLTRB(
                    Space.lg,
                    Space.md,
                    Space.lg,
                    Space.md,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(child: ListenVisionMark(size: 60)),
                      const SizedBox(height: Space.sm),
                      Text(
                        progress,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: ListenVisionColors.secondaryText,
                        ),
                      ),
                      const SizedBox(height: Space.sm),
                      LinearProgressIndicator(
                        value: (_step + 1) / _stages.length,
                        semanticsLabel: 'Tutorial progress',
                      ),
                      const SizedBox(height: Space.md),
                      Semantics(
                        header: true,
                        child: Text(
                          stage.title,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.headlineMedium,
                        ),
                      ),
                      const SizedBox(height: Space.md),
                      Text(
                        _stageText,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyLarge,
                      ),
                      const SizedBox(height: Space.md),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(Space.sm),
                          child: Column(
                            children: [
                              _NarrationWave(
                                animated:
                                    _speaking &&
                                    !MediaQuery.disableAnimationsOf(context),
                                speaking: _speaking,
                              ),
                              const SizedBox(height: Space.sm),
                              Semantics(
                                liveRegion: true,
                                child: Text(
                                  _status.isEmpty ? 'Ready' : _status,
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              ColoredBox(
                color: ListenVisionColors.navy,
                child: Padding(
                  padding: const EdgeInsets.all(Space.md),
                  child: Column(
                    spacing: Space.sm,
                    children: [
                      Row(
                        spacing: Space.sm,
                        children: [
                          Expanded(
                            child: _tutorialAction(
                              'Replay',
                              disabled ? null : _replay,
                            ),
                          ),
                          Expanded(
                            child: _tutorialAction(
                              'Pause',
                              disabled || !(_preparingSpeech || _speaking)
                                  ? null
                                  : _pause,
                            ),
                          ),
                          if (widget.voiceEnabled)
                            Expanded(
                              flex: 2,
                              child: _tutorialAction(
                                _voiceTurn
                                    ? 'Cancel voice command'
                                    : 'Voice commands',
                                disabled ? null : _toggleVoice,
                              ),
                            ),
                        ],
                      ),
                      Row(
                        spacing: Space.sm,
                        children: [
                          OutlinedButton(
                            onPressed: disabled
                                ? null
                                : () => _end(TutorialOutcome.skipped),
                            child: const Text('Skip'),
                          ),
                          Expanded(
                            child: FilledButton(
                              onPressed: disabled ? null : _advance,
                              child: Text(_lastStage ? 'Open app' : 'Continue'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tutorialAction(String label, VoidCallback? action) => OutlinedButton(
    onPressed: action,
    style: OutlinedButton.styleFrom(
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.symmetric(
        horizontal: Space.xs,
        vertical: Space.sm,
      ),
      textStyle: Theme.of(context).textTheme.labelMedium?.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
    ),
    child: Text(label, textAlign: TextAlign.center),
  );
}

class _NarrationWave extends StatefulWidget {
  const _NarrationWave({required this.animated, required this.speaking});
  final bool animated, speaking;

  @override
  State<_NarrationWave> createState() => _NarrationWaveState();
}

class _NarrationWaveState extends State<_NarrationWave>
    with SingleTickerProviderStateMixin {
  late final AnimationController _beat = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1450),
  );

  @override
  void initState() {
    super.initState();
    if (widget.animated) _beat.repeat();
  }

  @override
  void didUpdateWidget(covariant _NarrationWave oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animated == oldWidget.animated) return;
    if (widget.animated) {
      _beat.repeat();
    } else {
      _beat.reset();
    }
  }

  @override
  void dispose() {
    _beat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: AnimatedBuilder(
      animation: _beat,
      builder: (_, _) => CustomPaint(
        size: const Size(108, 24),
        painter: _WavePainter(_beat.value, widget.speaking),
      ),
    ),
  );
}

class _WavePainter extends CustomPainter {
  const _WavePainter(this.phase, this.speaking);
  final double phase;
  final bool speaking;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = speaking ? ListenVisionColors.amber : ListenVisionColors.outline
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 15; i++) {
      final x = size.width * (i + 1) / 16;
      final wave = (math.sin(i * .82 + phase * 2 * math.pi) + 1) / 2;
      final half = speaking ? 2.0 + wave * 8.0 : 2.0;
      canvas.drawLine(
        Offset(x, size.height / 2 - half),
        Offset(x, size.height / 2 + half),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WavePainter oldDelegate) =>
      oldDelegate.phase != phase || oldDelegate.speaking != speaking;
}
