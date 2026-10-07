import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../controllers/guidance_controller.dart';
import '../services/voice_command_service.dart';
import 'camera_screen.dart';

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
  bool _voiceEnabled = true;
  bool _debug = false;
  String _feedback = '';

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

  Future<void> _announce(String message) async {
    if (!mounted) return;
    setState(() => _feedback = message);
    await _guidance.announceSetting(message);
  }

  String _rateName(double value) => value < 0.5
      ? 'slow'
      : value > 0.5
      ? 'fast'
      : 'normal';

  Widget _microphone() => OutlinedButton.icon(
    icon: Icon(_voice.listening ? Icons.mic_off : Icons.mic),
    label: Text(
      _voice.listening ? 'Cancel voice command' : 'Activate voice commands',
    ),
    onPressed: _guidance.stopping || !_voiceEnabled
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
            Semantics(
              header: true,
              child: const Text(
                'Settings',
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
              ),
            ),
            ExpansionTile(
              title: const Text('Audio and feedback settings'),
              children: [
                const ListTile(title: Text('Speech Settings')),
                SwitchListTile(
                  title: const Text('Speech enabled'),
                  subtitle: const Text(
                    'Obstacle warnings and control confirmations',
                  ),
                  value: _guidance.audioSettings.speechEnabled,
                  onChanged: (enabled) async {
                    await _guidance.updateAudioSettings(
                      _guidance.audioSettings.copyWith(speechEnabled: enabled),
                    );
                    await _announce(
                      'Speech ${enabled ? 'enabled' : 'disabled'}',
                    );
                  },
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Speech rate: ${_rateName(_guidance.audioSettings.speechRate)}',
                      ),
                      Slider(
                        min: 0.25,
                        max: 0.75,
                        divisions: 4,
                        value: _guidance.audioSettings.speechRate,
                        label: _rateName(_guidance.audioSettings.speechRate),
                        semanticFormatterCallback: (value) =>
                            'Speech rate ${_rateName(value)}',
                        onChanged: (rate) => unawaited(
                          _guidance.updateAudioSettings(
                            _guidance.audioSettings.copyWith(speechRate: rate),
                          ),
                        ),
                        onChangeEnd: (rate) => unawaited(
                          _announce('Speech rate ${_rateName(rate)}'),
                        ),
                      ),
                      const Text(
                        'Choose your speech voice in Android text-to-speech settings.',
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Audio Feedback',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const Text(
                        'Use Android media volume buttons to adjust speech volume.',
                      ),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
                SwitchListTile(
                  title: const Text('Haptic warning'),
                  subtitle: const Text(
                    'Brief feedback for very close obstacles',
                  ),
                  value: _guidance.hapticEnabled,
                  onChanged: (enabled) {
                    _guidance.setHapticEnabled(enabled);
                    unawaited(
                      _announce(
                        'Haptic warnings ${enabled ? 'enabled' : 'disabled'}',
                      ),
                    );
                  },
                ),
              ],
            ),
            ExpansionTile(
              title: const Text('Voice Commands'),
              children: [
                SwitchListTile(
                  title: const Text('Voice commands enabled'),
                  value: _voiceEnabled,
                  onChanged: (enabled) async {
                    if (!enabled) await _voice.cancel();
                    if (!mounted) return;
                    setState(() => _voiceEnabled = enabled);
                    await _announce(
                      'Voice commands ${enabled ? 'enabled' : 'disabled'}',
                    );
                  },
                ),
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Activate the microphone, then say “Start guidance” or “Stop guidance”. Recognition uses Android speech services; availability and offline support depend on your device.',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _microphone(),
            Semantics(liveRegion: true, child: Text(_voice.status)),
            ExpansionTile(
              title: const Text('Help / Tutorial'),
              children: const [
                Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Start Guidance opens the rear camera. Hold the phone facing your walking direction. Listen for short obstacle warnings, such as “Person ahead, very close”. Press Stop Guidance to return here. Voice commands supplement the buttons. Distance is approximate; guidance does not detect every hazard or replace a mobility aid.',
                  ),
                ),
              ],
            ),
            if (kDebugMode)
              SwitchListTile(
                title: const Text('Developer diagnostics'),
                subtitle: const Text(
                  'Show detailed camera guidance data. Debug logs remain available.',
                ),
                value: _debug,
                onChanged: (enabled) {
                  setState(() => _debug = enabled);
                  unawaited(
                    _announce(
                      'Developer diagnostics ${enabled ? 'enabled' : 'disabled'}',
                    ),
                  );
                },
              ),
            if (_feedback.isNotEmpty)
              Semantics(liveRegion: true, child: Text(_feedback)),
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
          widget.cameraBuilder?.call(_guidance, _debug) ??
              CameraScreen(
                key: const ValueKey('live-camera'),
                controller: _guidance,
                debugDiagnostics: _debug,
              ),
          SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: SingleChildScrollView(
                      child: Container(
                        width: double.infinity,
                        color: const Color(0xEE121212),
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                _guidance.guidanceText,
                                style: const TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            _status(),
                            if (kDebugMode && _debug) ...[
                              Text(
                                'Confidence: ${_guidance.decision == null ? 'unknown' : '${(_guidance.decision!.observation.detection.confidence * 100).round()}%'}',
                              ),
                              Text(
                                'Distance: ${_guidance.decision?.observation.distanceMeters?.toStringAsFixed(2) ?? 'unknown'} m',
                              ),
                              Text('Proximity: ${_guidance.proximityText}'),
                              Text(
                                'Priority: ${_guidance.decision?.score ?? 'none'}',
                              ),
                              Text(
                                'Temporal state: ${_guidance.temporalStateText}',
                              ),
                              const Text(
                                'Processing and full diagnostics: debug console',
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Container(
                  color: const Color(0xEE121212),
                  padding: const EdgeInsets.all(20),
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
                      if (_voiceEnabled) ...[
                        const SizedBox(height: 12),
                        _microphone(),
                        Semantics(liveRegion: true, child: Text(_voice.status)),
                      ],
                    ],
                  ),
                ),
              ],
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
