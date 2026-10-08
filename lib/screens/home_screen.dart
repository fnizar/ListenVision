import 'dart:async';
import 'package:flutter/material.dart';
import '../controllers/guidance_controller.dart';
import '../services/voice_command_service.dart';
import 'camera_screen.dart';

class HomeScreen extends StatefulWidget {
  /// Injected controllers keep accessibility tests independent of hardware.
  final GuidanceController? controller;
  final VoiceCommandController? voiceController;
  final Widget Function(GuidanceController)? cameraBuilder;
  const HomeScreen({
    super.key,
    this.controller,
    this.voiceController,
    this.cameraBuilder,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  late final GuidanceController _guidance;
  late final VoiceCommandController _voice;

  @override
  void initState() {
    super.initState();
    _guidance = widget.controller ?? GuidanceController();
    _voice =
        widget.voiceController ??
        VoiceCommandController(
          onListeningChanged: _guidance.setVoiceListening,
          onCommand: _guidance.handleCommand,
        );
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    _guidance.setForeground(foreground);
    // Permission dialogs can temporarily make the app inactive. Cancel only on
    // actual backgrounding so the first microphone grant can finish normally.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      unawaited(_voice.cancel());
    }
  }

  Future<void> _toggleGuidance() async {
    await _voice.cancel();
    if (!mounted) return;
    if (_guidance.cameraRequested) {
      await _guidance.stop();
    } else {
      _guidance.start();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (widget.voiceController == null) _voice.dispose();
    if (widget.controller == null) _guidance.dispose();
    super.dispose();
  }

  Widget _camera() => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, result) {
      if (!didPop) unawaited(_toggleGuidance());
    },
    child: Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          widget.cameraBuilder?.call(_guidance) ??
              CameraScreen(controller: _guidance),
          Align(
            alignment: Alignment.bottomCenter,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(64, 64),
                    ),
                    onPressed: _guidance.stopping ? null : _toggleGuidance,
                    icon: const Icon(Icons.stop),
                    label: const Text('Stop Guidance'),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_guidance, _voice]),
    builder: (context, _) => _guidance.cameraRequested
        ? _camera()
        : Scaffold(
            appBar: AppBar(title: const Text('ListenVision')),
            body: SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Hear concise warnings about nearby obstacles.',
                      style: TextStyle(fontSize: 22),
                    ),
                    const SizedBox(height: 20),
                    Semantics(
                      liveRegion: true,
                      label: 'System state: ${_guidance.stateDescription}',
                      excludeSemantics: true,
                      child: Text(
                        'State: ${_guidance.stateText}',
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (_guidance.stateDescription != _guidance.stateText)
                      Text(_guidance.stateDescription),
                    if (_guidance.audioIssue != null)
                      Semantics(
                        liveRegion: true,
                        child: Text(_guidance.audioIssue!),
                      ),
                    const SizedBox(height: 16),
                    Semantics(liveRegion: true, child: Text(_voice.status)),
                    const SizedBox(height: 16),
                    ExpansionTile(
                      title: const Text('Audio and feedback settings'),
                      children: [
                        SwitchListTile(
                          title: const Text('Speech enabled'),
                          subtitle: const Text(
                            'Obstacle warnings and control confirmations',
                          ),
                          value: _guidance.audioSettings.speechEnabled,
                          onChanged: (enabled) => unawaited(
                            _guidance.updateAudioSettings(
                              _guidance.audioSettings.copyWith(
                                speechEnabled: enabled,
                              ),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Speech rate: slow to fast'),
                              Semantics(
                                label: 'Speech rate',
                                child: Slider(
                                  min: 0.25,
                                  max: 0.75,
                                  divisions: 4,
                                  value: _guidance.audioSettings.speechRate,
                                  label:
                                      '${(_guidance.audioSettings.speechRate * 100).round()}%',
                                  semanticFormatterCallback: (value) =>
                                      'Speech rate ${(value * 100).round()} percent',
                                  onChanged: (rate) => unawaited(
                                    _guidance.updateAudioSettings(
                                      _guidance.audioSettings.copyWith(
                                        speechRate: rate,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const Text(
                                'Use Android media volume buttons to adjust speech volume.',
                              ),
                              const SizedBox(height: 12),
                            ],
                          ),
                        ),
                        SwitchListTile(
                          title: const Text('Haptic warning'),
                          subtitle: const Text(
                            'Brief feedback for very close obstacles',
                          ),
                          value: _guidance.hapticEnabled,
                          onChanged: _guidance.setHapticEnabled,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            bottomNavigationBar: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _guidance.stopping ? null : _toggleGuidance,
                        child: Text(
                          _guidance.cameraRequested
                              ? 'Stop Guidance'
                              : 'Start Guidance',
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        icon: Icon(
                          _voice.listening ? Icons.mic_off : Icons.mic,
                        ),
                        label: Text(
                          _voice.listening
                              ? 'Cancel voice command'
                              : 'Activate voice commands',
                        ),
                        onPressed: _guidance.stopping
                            ? null
                            : () => unawaited(
                                _voice.listening
                                    ? _voice.cancel()
                                    : _voice.listen(),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
  );
}
