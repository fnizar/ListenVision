import 'package:flutter/services.dart';

enum TutorialOutcome { completed, skipped }

class TutorialStore {
  const TutorialStore();
  static const _channel = MethodChannel('listenvision/accessibility');

  Future<bool> needsIntroduction() async =>
      await _channel.invokeMethod<String>('tutorialOutcome') == null;

  Future<void> finish(TutorialOutcome outcome) =>
      _channel.invokeMethod<void>('finishTutorial', outcome.name);
}

abstract interface class TutorialNarrator {
  Future<bool> speak(String text, {required VoidCallback onStarted});
  Future<bool> stop();
  void dispose();
}

/// One native confirmation-style utterance at a time, using Android's selected
/// TTS engine and voice. The platform reports the actual utterance start.
class AndroidTutorialNarrator implements TutorialNarrator {
  AndroidTutorialNarrator({required this.rate}) {
    _handlerOwner = this;
    _channel.setMethodCallHandler(_onEvent);
  }

  static const _channel = MethodChannel('listenvision/tutorial_speech');
  static int _nextId = 0;
  static AndroidTutorialNarrator? _handlerOwner;
  final double rate;
  int? _activeId;
  VoidCallback? _activeStart;

  Future<void> _onEvent(MethodCall call) async {
    if (call.method == 'started' && call.arguments == _activeId) {
      _activeStart?.call();
    }
  }

  @override
  Future<bool> speak(String text, {required VoidCallback onStarted}) async {
    final id = ++_nextId;
    _activeId = id;
    _activeStart = onStarted;
    try {
      return await _channel.invokeMethod<bool>('speak', {
            'id': id,
            'text': text,
            'rate': rate,
          }) ??
          false;
    } finally {
      if (_activeId == id) {
        _activeId = null;
        _activeStart = null;
      }
    }
  }

  @override
  Future<bool> stop() async {
    _activeId = null;
    _activeStart = null;
    try {
      return await _channel.invokeMethod<bool>('stop') ?? false;
    } on MissingPluginException {
      // A host with no tutorial speech handler has no tutorial audio to stop.
      return true;
    }
  }

  @override
  void dispose() {
    _activeId = null;
    _activeStart = null;
    if (identical(_handlerOwner, this)) {
      _handlerOwner = null;
      _channel.setMethodCallHandler(null);
    }
  }
}

enum TutorialCommand { skip, continueTutorial, replay }

TutorialCommand? parseTutorialCommand(String words) {
  final command = words
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z\s]'), '')
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ');
  return switch (command) {
    'skip' || 'skip tutorial' => TutorialCommand.skip,
    'continue' || 'continue tutorial' => TutorialCommand.continueTutorial,
    'replay' || 'replay narration' => TutorialCommand.replay,
    _ => null,
  };
}
