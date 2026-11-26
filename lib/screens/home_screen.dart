import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../controllers/guidance_controller.dart';
import '../services/settings_preferences.dart';
import '../services/startup_announcement_service.dart';
import '../services/tiered_priority_service.dart';
import '../services/tutorial_service.dart';
import '../services/voice_command_service.dart';
import '../theme/listenvision_theme.dart';
import '../widgets/guidance_settings.dart';
import '../widgets/home_voice_gesture.dart';
import '../widgets/product_ui.dart';
import 'camera_screen.dart';
import 'help_screen.dart';
import 'live_guidance_screen.dart';
import 'settings_screen.dart';
import 'tutorial_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.controller,
    this.voiceController,
    this.voiceEngine,
    this.cameraBuilder,
    this.settingsStore,
    this.tutorialStore,
    this.tutorialNarratorBuilder,
  });

  final GuidanceController? controller;
  final VoiceCommandController? voiceController;
  final VoiceRecognitionEngine? voiceEngine;
  final SettingsStore? settingsStore;
  final TutorialStore? tutorialStore;
  final TutorialNarrator Function()? tutorialNarratorBuilder;

  /// Keeps presentation tests independent of camera hardware.
  final Widget Function(GuidanceController, bool)? cameraBuilder;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  late final GuidanceController _guidance;
  late final VoiceCommandController _voice;
  late final Future<void> _settingsLoaded;
  late final SettingsStore? _settingsStore;
  late final TutorialStore? _tutorialStore;
  late final Listenable _changes;
  final _display = ValueNotifier((
    voice: true,
    largeText: false,
    developer: false,
  ));
  final _settingsFeedback = ValueNotifier('');
  final _startup = StartupAnnouncementService();
  MaterialPageRoute<void>? _settingsRoute;
  MaterialPageRoute<void>? _helpRoute;
  bool _welcomeClaimed = false;
  bool _tutorialOpen = false;
  bool _foreground = true;
  int _interactionGeneration = 0;

  bool get _voiceEnabled => _display.value.voice;
  bool get _largeText => _display.value.largeText;
  bool get _developerMode => _display.value.developer;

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
    _changes = Listenable.merge([
      _guidance,
      _voice,
      _display,
      _settingsFeedback,
    ]);
    WidgetsBinding.instance.addObserver(this);
    _foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    _settingsStore = widget.settingsStore ?? SettingsStore.forPlatform;
    _tutorialStore =
        widget.tutorialStore ??
        (SettingsStore.forPlatform == null ? null : const TutorialStore());
    _settingsLoaded = _restoreSettings();
    _scheduleWelcome();
  }

  Future<void> _restoreSettings() async {
    try {
      final saved = await _settingsStore?.load().timeout(
        const Duration(seconds: 2),
      );
      if (!mounted || saved == null) return;
      _display.value = (
        voice: saved.voiceEnabled,
        largeText: saved.largeText,
        developer: false,
      );
      _guidance.setHapticEnabled(saved.hapticsEnabled);
      unawaited(_guidance.updateAudioSettings(saved.audio));
    } on MissingPluginException {
      // Preferences are stored by Android.
    } on PlatformException catch (error) {
      debugPrint('ListenVision settings load failed: ${error.code}');
    } on TimeoutException {
      debugPrint('ListenVision settings load timed out.');
    }
  }

  Future<bool> _saveSettings() async {
    try {
      await _settingsStore?.save(
        SettingsPreferences(
          audio: _guidance.audioSettings,
          voiceEnabled: _voiceEnabled,
          largeText: _largeText,
          hapticsEnabled: _guidance.hapticEnabled,
        ),
      );
      return true;
    } on MissingPluginException {
      return true;
    } on PlatformException catch (error) {
      debugPrint('ListenVision settings save failed: ${error.code}');
      return false;
    }
  }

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

  void _claimInteraction() {
    ++_interactionGeneration;
    _welcomeClaimed = true;
  }

  Future<void> _welcome() async {
    final generation = _interactionGeneration;
    await _settingsLoaded;
    if (_welcomeClaimed || !_homeReady(generation)) return;
    _welcomeClaimed = true;
    final needsIntroduction = await _needsIntroduction();
    if (!_homeReady(generation)) {
      if (mounted && !_foreground) _welcomeClaimed = false;
      return;
    }
    if (needsIntroduction) {
      await _openTutorial();
      return;
    }
    final message = await _startup.messageForOpening();
    if (!_homeReady(generation)) return;
    for (final phrase in StartupAnnouncementService.phrases(
      message,
      voiceEnabled: _voiceEnabled,
    )) {
      if (!_homeReady(generation)) return;
      await _guidance.announceSetting(
        phrase,
        shouldSpeak: () => _homeReady(generation),
      );
    }
  }

  Future<bool> _needsIntroduction() async {
    final store = _tutorialStore;
    if (store == null) return false;
    try {
      return await store.needsIntroduction().timeout(
        const Duration(seconds: 2),
      );
    } on PlatformException catch (error) {
      debugPrint('ListenVision tutorial history unavailable: ${error.code}');
    } on MissingPluginException {
      return false;
    } on TimeoutException {
      return false;
    }
    return false;
  }

  Future<void> _openTutorial() async {
    if (_tutorialOpen ||
        !_foreground ||
        _guidance.cameraRequested ||
        _guidance.stopping) {
      return;
    }
    _tutorialOpen = true;
    _claimInteraction();
    try {
      await _voice.cancel();
      await _guidance.quietSetupSpeech();
      if (!mounted || !_foreground || _guidance.cameraRequested) return;
      final narrator =
          widget.tutorialNarratorBuilder?.call() ??
          AndroidTutorialNarrator(rate: _guidance.audioSettings.speechRate * 2);
      final outcome = await Navigator.of(context).push<TutorialOutcome>(
        MaterialPageRoute<TutorialOutcome>(
          settings: const RouteSettings(name: '/tutorial'),
          builder: (_) => _scaled(
            TutorialScreen(
              narrator: narrator,
              recognizer: widget.voiceEngine ?? AndroidVoiceRecognitionEngine(),
              narrationEnabled: _guidance.audioSettings.speechEnabled,
              voiceEnabled: _voiceEnabled,
            ),
          ),
        ),
      );
      if (outcome != null) {
        try {
          await _tutorialStore?.finish(outcome);
        } on PlatformException catch (error) {
          debugPrint(
            'ListenVision tutorial outcome could not be saved: ${error.code}',
          );
          if (mounted) {
            await _guidance.announceSetting(
              'The tutorial progress could not be saved.',
            );
          }
        } on MissingPluginException {
          // This host has no Android tutorial history.
        }
      }
    } finally {
      _tutorialOpen = false;
    }
  }

  Future<void> _activateVoice() async {
    final generation = _interactionGeneration;
    await _settingsLoaded;
    if (!mounted ||
        !_foreground ||
        !_voiceEnabled ||
        _guidance.stopping ||
        _tutorialOpen ||
        _voice.listening ||
        generation != _interactionGeneration) {
      return;
    }
    _claimInteraction();
    final session = _interactionGeneration;
    await _voice.listen(
      beforeListening: () => _guidance.announceVoiceFeedback(
        'Voice commands activated.',
        shouldSpeak: () =>
            mounted &&
            _foreground &&
            _voiceEnabled &&
            _voice.listening &&
            session == _interactionGeneration,
      ),
    );
  }

  Future<void> _toggleVoice() async {
    if (_voice.listening) {
      _claimInteraction();
      await _voice.cancel();
    } else {
      await _activateVoice();
    }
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
    _claimInteraction();
    await _voice.cancel();
    await _settingsLoaded;
    if (!mounted || _tutorialOpen) return;
    if (_guidance.cameraRequested) {
      await _guidance.stop();
    } else {
      _guidance.start();
    }
  }

  Future<void> _announceSetting(String message) async {
    if (!mounted) return;
    _claimInteraction();
    final generation = _interactionGeneration;
    _settingsFeedback.value = message;
    await _guidance.announceSetting(
      message,
      shouldSpeak: () => mounted && generation == _interactionGeneration,
    );
  }

  Future<void> _confirmSetting(String message, {bool persist = true}) async {
    final saving = persist ? _saveSettings() : Future<bool>.value(true);
    await _announceSetting(message);
    if (!await saving && mounted && _settingsRoute?.isCurrent == true) {
      await _announceSetting(
        'The change applies for this session. Saving failed.',
      );
    }
  }

  Future<void> _handleVoiceCommand(VoiceCommand command) async {
    if (!mounted) return;
    if (command == VoiceCommand.openSettings) {
      await _openSettings();
      return;
    }
    if (command == VoiceCommand.startGuidance &&
        (_settingsRoute != null || _helpRoute != null)) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
    await _guidance.handleCommand(command);
  }

  Future<void> _openSettings() async {
    _claimInteraction();
    await _voice.cancel();
    if (!mounted || !_foreground) return;
    if (_guidance.cameraRequested) await _guidance.stop();
    await _settingsLoaded;
    if (!mounted ||
        !_foreground ||
        _guidance.cameraRequested ||
        _guidance.stopping) {
      return;
    }

    final navigator = Navigator.of(context);
    final existing = _settingsRoute;
    if (existing != null) {
      if (!existing.isCurrent) navigator.popUntil((route) => route == existing);
    } else {
      final route = MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/settings'),
        builder: (_) => _routeContent(_settings),
      );
      _settingsFeedback.value = '';
      _settingsRoute = route;
      unawaited(
        navigator.push(route).whenComplete(() => _settingsRoute = null),
      );
    }
    await _guidance.announceSetting('Settings opened.');
  }

  Future<void> _openHelp() async {
    _claimInteraction();
    await _voice.cancel();
    if (!mounted || !_foreground || _helpRoute != null) return;
    final route = MaterialPageRoute<void>(
      settings: const RouteSettings(name: '/help'),
      builder: (_) => _routeContent(
        () => HelpScreen(
          voiceButton: _routeMicrophone(),
          voiceStatus: _voiceFeedback(),
          onReplayTutorial: () => unawaited(_openTutorial()),
        ),
      ),
    );
    _helpRoute = route;
    unawaited(
      Navigator.of(context).push(route).whenComplete(() => _helpRoute = null),
    );
    await _guidance.announceSetting('Help and commands opened.');
  }

  Widget _routeContent(Widget Function() builder) => PopScope<void>(
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) {
        _claimInteraction();
        unawaited(_voice.cancel());
      }
    },
    child: ListenableBuilder(
      listenable: _changes,
      builder: (context, _) => _scaled(builder()),
    ),
  );

  Widget _scaled(Widget child) => MediaQuery.withClampedTextScaling(
    minScaleFactor: _largeText ? 1.3 : 0,
    child: child,
  );

  Future<void> _openVoiceSelection() async {
    await _voice.cancel();
    await _announceSetting('Opening voice selection.');
    if (!mounted || !_foreground || _settingsRoute?.isCurrent != true) return;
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

  Future<void> _previewSpeech() async {
    await _voice.cancel();
    if (!mounted || !_foreground || _settingsRoute?.isCurrent != true) return;
    await _announceSetting('This is a sample of ListenVision guidance.');
  }

  Future<void> _changeVoice(bool enabled) async {
    _display.value = (
      voice: enabled,
      largeText: _largeText,
      developer: _developerMode,
    );
    if (!enabled) await _voice.cancel();
    if (!mounted) return;
    await _confirmSetting(
      'Voice commands ${enabled ? 'enabled' : 'disabled'}.',
    );
  }

  void _changeSpeech(bool enabled) {
    unawaited(
      _guidance.updateAudioSettings(
        _guidance.audioSettings.copyWith(speechEnabled: enabled),
      ),
    );
    unawaited(_confirmSetting('Speech ${enabled ? 'enabled' : 'disabled'}.'));
  }

  void _changeSpeechRate(double rate) => unawaited(
    _guidance.updateAudioSettings(
      _guidance.audioSettings.copyWith(speechRate: rate),
    ),
  );

  void _changeHaptics(bool enabled) {
    _guidance.setHapticEnabled(enabled);
    unawaited(
      _confirmSetting('Haptic feedback ${enabled ? 'enabled' : 'disabled'}.'),
    );
  }

  void _changeLargeText(bool enabled) {
    _display.value = (
      voice: _voiceEnabled,
      largeText: enabled,
      developer: _developerMode,
    );
    unawaited(
      _confirmSetting('Larger text ${enabled ? 'enabled' : 'disabled'}.'),
    );
  }

  void _changeDeveloperMode(bool enabled) {
    _display.value = (
      voice: _voiceEnabled,
      largeText: _largeText,
      developer: enabled,
    );
    unawaited(
      _confirmSetting(
        'Developer mode ${enabled ? 'enabled' : 'disabled'}.',
        persist: false,
      ),
    );
  }

  String get _voiceLabel =>
      _voice.listening ? 'Cancel voice command' : 'Activate voice commands';
  IconData get _voiceIcon => _voice.listening ? Icons.mic_off : Icons.mic_none;

  Widget? _routeMicrophone() => !_voiceEnabled
      ? null
      : IconButton(
          tooltip: _voiceLabel,
          icon: Icon(_voiceIcon),
          onPressed: () => unawaited(_toggleVoice()),
        );

  String? get _voiceMessage =>
      !_voiceEnabled || _voice.status == VoiceCommandController.activationHint
      ? null
      : _voice.status;

  Widget? _voiceFeedback() {
    final message = _voiceMessage;
    return message == null ? null : _feedback(message);
  }

  Widget _feedback(String message) => Padding(
    padding: const EdgeInsets.only(bottom: Space.lg),
    child: Semantics(liveRegion: true, child: Text(message)),
  );

  Widget _settings() => SettingsScreen(
    voiceButton: _routeMicrophone(),
    feedback: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ?_voiceFeedback(),
        if (_settingsFeedback.value.isNotEmpty)
          _feedback(_settingsFeedback.value),
        if (_guidance.audioIssue case final issue?) _feedback(issue),
      ],
    ),
    sections: GuidanceSettings(
      audio: _guidance.audioSettings,
      voiceEnabled: _voiceEnabled,
      hapticsEnabled: _guidance.hapticEnabled,
      largeText: _largeText,
      developerMode: _developerMode,
      openVoiceSelection: () => unawaited(_openVoiceSelection()),
      previewSpeech: _guidance.audioSettings.speechEnabled
          ? () => unawaited(_previewSpeech())
          : null,
      onSpeechRateChanged: _changeSpeechRate,
      onSpeechRateCommitted: (rate) => unawaited(
        _confirmSetting('Speech rate ${GuidanceSettings.rateLabel(rate)}.'),
      ),
      onVoiceChanged: (enabled) => unawaited(_changeVoice(enabled)),
      onSpeechChanged: _changeSpeech,
      onHapticsChanged: _changeHaptics,
      onLargeTextChanged: _changeLargeText,
      onDeveloperChanged: _changeDeveloperMode,
      openHelp: () => unawaited(_openHelp()),
    ),
  );

  Widget _home() {
    final theme = Theme.of(context);
    final branding = Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const ListenVisionMark(size: 96),
        const SizedBox(height: Space.lg),
        Semantics(
          header: true,
          child: Text(
            'ListenVision',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineMedium,
          ),
        ),
        const SizedBox(height: Space.sm),
        Text(
          'Spoken obstacle warnings from your rear camera.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: ListenVisionColors.secondaryText,
          ),
        ),
      ],
    );
    return Scaffold(
      body: ProductScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_voiceEnabled && !MediaQuery.accessibleNavigationOf(context))
              HomeVoiceGesture(
                onActivate: () => unawaited(_activateVoice()),
                child: branding,
              )
            else
              branding,
            const SizedBox(height: Space.xl),
            ProductStatus(
              title: _guidance.stopping
                  ? 'Stopping guidance'
                  : _guidance.stateText,
              description: _guidance.stopping
                  ? 'Releasing the camera.'
                  : 'Camera off.',
              icon: Icons.videocam_off_outlined,
            ),
            const SizedBox(height: Space.lg),
            if (_guidance.audioIssue case final issue?) _feedback(issue),
            FilledButton.icon(
              onPressed: _guidance.stopping ? null : _toggleGuidance,
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Start Guidance'),
            ),
            const SizedBox(height: Space.md),
            OutlinedButton.icon(
              onPressed: _guidance.stopping || !_voiceEnabled
                  ? null
                  : () => unawaited(_toggleVoice()),
              icon: Icon(_voiceIcon),
              label: Text(_voiceLabel),
            ),
            if (!_voiceEnabled) ...[
              const SizedBox(height: Space.sm),
              const Text('Voice commands are off. Enable them in Settings.'),
            ],
            if (_voiceFeedback() case final feedback?) ...[
              const SizedBox(height: Space.sm),
              feedback,
            ],
            const SizedBox(height: Space.xl),
            Card(
              child: Column(
                children: [
                  ProductNavigationRow(
                    icon: Icons.settings_outlined,
                    title: 'Settings',
                    onTap: _guidance.stopping
                        ? null
                        : () => unawaited(_openSettings()),
                  ),
                  const Divider(
                    height: 1,
                    indent: Space.lg,
                    endIndent: Space.lg,
                  ),
                  ProductNavigationRow(
                    icon: Icons.help_outline_rounded,
                    title: 'Help and commands',
                    onTap: () => unawaited(_openHelp()),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _camera() => LiveGuidanceScreen(
    controller: _guidance,
    developer: _developerMode,
    listening: _voice.listening,
    voiceStatus: _voiceMessage,
    onStop: () => unawaited(_toggleGuidance()),
    onVoice: _voiceEnabled ? () => unawaited(_toggleVoice()) : null,
    preview: (onHealthChanged) =>
        widget.cameraBuilder?.call(_guidance, _developerMode) ??
        CameraScreen(
          key: const ValueKey('live-camera'),
          controller: _guidance,
          debugDiagnostics: _developerMode,
          onHealthChanged: onHealthChanged,
        ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _changes,
    builder: (context, _) =>
        _scaled(_guidance.cameraRequested ? _camera() : _home()),
  );

  @override
  void dispose() {
    ++_interactionGeneration;
    WidgetsBinding.instance.removeObserver(this);
    if (widget.voiceController == null) _voice.dispose();
    if (widget.controller == null) _guidance.dispose();
    _display.dispose();
    _settingsFeedback.dispose();
    super.dispose();
  }
}
