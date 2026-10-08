import 'dart:async';
import 'package:flutter/material.dart';
import '../controllers/guidance_controller.dart';
import '../services/voice_command_service.dart';
import 'camera_screen.dart';
import '../widgets/navigation_overlay.dart';

class HomeScreen extends StatefulWidget {
  final GuidanceController? controller;
  final VoiceCommandController? voiceController;

  /// Keeps presentation tests independent of camera hardware.
  final Widget Function(GuidanceController, bool)? cameraBuilder;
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
    _guidance.setForeground(state == AppLifecycleState.resumed);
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

  Widget _microphone() => OutlinedButton.icon(
    icon: Icon(_voice.listening ? Icons.mic_off : Icons.mic),
    label: Text(
      _voice.listening ? 'Cancel voice command' : 'Activate voice commands',
    ),
    onPressed: _guidance.stopping
        ? null
        : () => unawaited(_voice.listening ? _voice.cancel() : _voice.listen()),
  );

  Widget _status() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(
        liveRegion: true,
        label: 'System state: ${_guidance.stateDescription}',
        excludeSemantics: true,
        child: Text(
          'State: ${_guidance.stateText}',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      if (_guidance.stateDescription != _guidance.stateText)
        Text(_guidance.stateDescription),
      if (_guidance.audioIssue != null)
        Semantics(liveRegion: true, child: Text(_guidance.audioIssue!)),
    ],
  );

  Widget _home() => Scaffold(
    appBar: AppBar(title: const Text('ListenVision')),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'AI obstacle awareness and audio guidance',
              style: TextStyle(fontSize: 24),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _guidance.stopping ? null : _toggleGuidance,
              icon: const Icon(Icons.play_arrow),
              label: const Text('Start Guidance'),
            ),
            const SizedBox(height: 20),
            _status(),
            const SizedBox(height: 20),
            _microphone(),
            Semantics(liveRegion: true, child: Text(_voice.status)),
          ],
        ),
      ),
    ),
  );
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
          widget.cameraBuilder?.call(_guidance, false) ??
              CameraScreen(
                key: const ValueKey('live-camera'),
                controller: _guidance,
              ),
          Align(
            alignment: Alignment.topCenter,
            child: SafeArea(
              bottom: false,
              child: NavigationWarningBanner(decision: _guidance.decision),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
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
    builder: (context, _) => _guidance.cameraRequested ? _camera() : _home(),
  );

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (widget.voiceController == null) _voice.dispose();
    if (widget.controller == null) _guidance.dispose();
    super.dispose();
  }
}
