import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../controllers/guidance_controller.dart';
import '../services/tiered_priority_service.dart';
import '../services/voice_command_service.dart';
import '../services/startup_announcement_service.dart';
import 'camera_screen.dart';
import '../widgets/reversing_camera_overlay.dart';
import '../widgets/brief_guidance_notice.dart';
import '../widgets/guidance_settings.dart';
import '../widgets/home_voice_gesture.dart';

class HomeScreen extends StatefulWidget {
  final GuidanceController? controller;
  final VoiceCommandController? voiceController;
  final VoiceRecognitionEngine? voiceEngine;

  /// Keeps presentation tests independent of camera hardware.
  final Widget Function(GuidanceController, bool)? cameraBuilder;
  const HomeScreen({
    super.key,
    this.controller,
    this.voiceController,
    this.voiceEngine,
    this.cameraBuilder,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  late final GuidanceController _guidance;
  late final VoiceCommandController _voice;
  bool _voiceEnabled = true;
  bool _largeText = false;
  bool _developerMode = false;
  String _settingsFeedback = '';
  final _settingsKey = GlobalKey();
  final _startup = StartupAnnouncementService();
  bool _welcomeClaimed = false;
  bool _foreground = true;
  int _interactionGeneration = 0;

  void _scheduleWelcome() {
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_welcome()));
    WidgetsBinding.instance.scheduleFrame();
  }

  bool _homeReady(int generation) =>
      mounted &&
      _foreground &&
      !_guidance.cameraRequested &&
      !_guidance.stopping &&
      !_voice.listening &&
      generation == _interactionGeneration;

  Future<void> _welcome() async {
    final generation = _interactionGeneration;
    if (_welcomeClaimed || !_homeReady(generation)) return;
    _welcomeClaimed = true;
    final message = await _startup.messageForOpening();
    if (!_homeReady(generation)) return;
    for (final phrase in StartupAnnouncementService.phrases(message)) {
      if (!_homeReady(generation)) return;
      await _guidance.announceSetting(
        phrase,
        shouldSpeak: () => _homeReady(generation),
      );
    }
  }

  Future<void> _activateVoice() async {
    if (!mounted ||
        !_foreground ||
        !_voiceEnabled ||
        _guidance.stopping ||
        _voice.listening) {
      return;
    }
    final generation = ++_interactionGeneration;
    _welcomeClaimed = true;
    await _voice.listen(
      beforeListening: () => _guidance.announceVoiceFeedback(
        'Voice commands activated. Listening.',
        shouldSpeak: () =>
            mounted &&
            _foreground &&
            _voiceEnabled &&
            _voice.listening &&
            generation == _interactionGeneration,
      ),
    );
  }

  Future<void> _toggleVoice() async {
    if (_voice.listening) {
      ++_interactionGeneration;
      await _voice.cancel();
    } else {
      await _activateVoice();
    }
  }

  @override
  void initState() {
    super.initState();
    _guidance =
        widget.controller ??
        GuidanceController(priorityPolicy: const TieredPriorityPolicy());
    _voice =
        widget.voiceController ??
        VoiceCommandController(
          engine: widget.voiceEngine,
          onListeningChanged: _guidance.setVoiceListening,
          onCommand: _handleVoiceCommand,
          onFailure: _guidance.announceVoiceFeedback,
        );
    WidgetsBinding.instance.addObserver(this);
    _foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    _scheduleWelcome();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground) ++_interactionGeneration;
    _guidance.setForeground(_foreground);
    if (_foreground && !_welcomeClaimed) _scheduleWelcome();
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      unawaited(_voice.cancel());
    }
  }

  Future<void> _toggleGuidance() async {
    ++_interactionGeneration;
    _welcomeClaimed = true;
    await _voice.cancel();
    if (!mounted) return;
    if (_guidance.cameraRequested) {
      await _guidance.stop();
    } else {
      _guidance.start();
    }
  }

  Future<void> _announceSetting(String message) async {
    if (!mounted) return;
    ++_interactionGeneration;
    _welcomeClaimed = true;
    setState(() => _settingsFeedback = message);
    await _guidance.announceSetting(message);
  }

  Future<void> _handleVoiceCommand(VoiceCommand command) async {
    await _guidance.handleCommand(command);
    if (command == VoiceCommand.openSettings && mounted) {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final settingsContext = _settingsKey.currentContext;
      if (settingsContext != null && settingsContext.mounted) {
        await Scrollable.ensureVisible(
          settingsContext,
          duration: const Duration(milliseconds: 300),
          alignment: 0,
        );
      }
    }
  }

  Future<void> _openVoiceSelection() async {
    await _announceSetting('Opening voice selection.');
    if (!mounted) return;
    try {
      await AndroidVoiceRecognitionEngine.openVoiceSettings();
    } on PlatformException catch (error) {
      await _announceSetting(
        error.message ?? 'Voice settings are unavailable.',
      );
    } on MissingPluginException {
      await _announceSetting(
        'Open Android text-to-speech settings to choose a voice.',
      );
    }
  }

  Widget _microphone() => OutlinedButton.icon(
    icon: Icon(_voice.listening ? Icons.mic_off : Icons.mic),
    label: Text(
      _voice.listening ? 'Cancel voice command' : 'Activate voice commands',
    ),
    onPressed: _guidance.stopping || !_voiceEnabled
        ? null
        : () => unawaited(_toggleVoice()),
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
    backgroundColor: const Color(0xFF080E1C),
    body: HomeVoiceGesture(
      onActivate: () => unawaited(_activateVoice()),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ExcludeSemantics(
                child: Center(
                  child: Container(
                    width: 76,
                    height: 76,
                    margin: const EdgeInsets.only(top: 16, bottom: 20),
                    decoration: BoxDecoration(
                      color: const Color(0xFF15263D),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: const Color(0xFF39536D)),
                    ),
                    child: const Icon(
                      Icons.hearing,
                      size: 42,
                      color: Color(0xFF86E7FF),
                    ),
                  ),
                ),
              ),
              Semantics(
                header: true,
                child: const Text(
                  'ListenVision',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 36,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'AI obstacle awareness and audio guidance',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 22, color: Color(0xFFBAC8DA)),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF86E7FF),
                  foregroundColor: Colors.black,
                  minimumSize: const Size(64, 80),
                  padding: const EdgeInsets.all(24),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
                onPressed: _guidance.stopping ? null : _toggleGuidance,
                icon: const Icon(Icons.play_arrow),
                label: const Text('Start Guidance'),
              ),
              const SizedBox(height: 20),
              _status(),
              const SizedBox(height: 20),
              _microphone(),
              Semantics(liveRegion: true, child: Text(_voice.status)),
              const SizedBox(height: 24),
              Semantics(
                header: true,
                child: const Text(
                  'Settings',
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
                ),
              ),
              GuidanceSettings(
                key: _settingsKey,
                controller: _guidance,
                openVoiceSelection: _openVoiceSelection,
                voiceEnabled: _voiceEnabled,
                largeText: _largeText,
                developerMode: _developerMode,
                announce: _announceSetting,
                onVoiceChanged: (enabled) async {
                  if (!enabled) await _voice.cancel();
                  if (!mounted) return;
                  setState(() => _voiceEnabled = enabled);
                  await _announceSetting(
                    'Voice commands ${enabled ? 'enabled' : 'disabled'}.',
                  );
                },
                onLargeTextChanged: (enabled) {
                  setState(() => _largeText = enabled);
                  unawaited(
                    _announceSetting(
                      'Larger text ${enabled ? 'enabled' : 'disabled'}',
                    ),
                  );
                },
                onDeveloperChanged: (enabled) {
                  setState(() => _developerMode = enabled);
                  unawaited(
                    _announceSetting(
                      'Developer mode ${enabled ? 'enabled' : 'disabled'}',
                    ),
                  );
                },
              ),
              if (_settingsFeedback.isNotEmpty)
                Semantics(liveRegion: true, child: Text(_settingsFeedback)),
            ],
          ),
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
          widget.cameraBuilder?.call(_guidance, _developerMode) ??
              CameraScreen(
                key: const ValueKey('live-camera'),
                controller: _guidance,
                debugDiagnostics: _developerMode,
              ),
          Align(
            alignment: Alignment.topCenter,
            child: SafeArea(
              bottom: false,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.55,
                ),
                child: SingleChildScrollView(
                  child: _developerMode
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            DeveloperReadout(controller: _guidance),
                            const ReversingCameraLegend(),
                          ],
                        )
                      : BriefGuidanceNotice(decision: _guidance.decision),
                ),
              ),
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FilledButton.icon(
                        onPressed: _guidance.stopping ? null : _toggleGuidance,
                        icon: const Icon(Icons.stop),
                        label: const Text('Stop Guidance'),
                      ),
                      if (_voiceEnabled)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Align(
                            alignment: Alignment.center,
                            child: SizedBox(
                              width: 64,
                              height: 64,
                              child: IconButton.outlined(
                                icon: Icon(
                                  _voice.listening ? Icons.mic_off : Icons.mic,
                                ),
                                style: IconButton.styleFrom(
                                  backgroundColor: Colors.black87,
                                  foregroundColor: Colors.white,
                                ),
                                tooltip: _voice.listening
                                    ? 'Cancel voice command'
                                    : 'Activate voice commands',
                                onPressed: _guidance.stopping
                                    ? null
                                    : () => unawaited(_toggleVoice()),
                              ),
                            ),
                          ),
                        ),
                    ],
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
    builder: (context, _) => MediaQuery.withClampedTextScaling(
      minScaleFactor: _largeText ? 1.3 : 0,
      child: _guidance.cameraRequested ? _camera() : _home(),
    ),
  );

  @override
  void dispose() {
    ++_interactionGeneration;
    WidgetsBinding.instance.removeObserver(this);
    if (widget.voiceController == null) _voice.dispose();
    if (widget.controller == null) _guidance.dispose();
    super.dispose();
  }
}
