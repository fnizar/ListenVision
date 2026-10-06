import 'package:flutter/foundation.dart';
import '../models/guidance_decision.dart';
import '../utils/position_utils.dart';
import '../utils/proximity_utils.dart';

/// Debug evidence only: does not influence decisions or speech scheduling.
class GuidanceDiagnostics {
  String? _lastSelection;

  /// Pure formatting/change detection, also usable in unit tests.
  /// "spoken" means platform acceptance, not proof of audible completion.
  String? cycle(
    GuidanceDecision? decision, {
    required String audioAction,
    String? audioMessage,
  }) {
    final observation = decision?.observation;
    final key = observation == null
        ? 'none'
        : '${observation.category}/${observation.position.name}/'
              '${observation.proximity.name}/${decision!.score}';
    if (key == _lastSelection && audioAction != 'spoken') return null;
    _lastSelection = key;
    if (decision == null) {
      return 'ListenVision Guidance Cycle\nDetected: none\nSelected: no\n'
          'Audio message: none\nAudio action: suppressed';
    }
    final current = decision.observation;
    return 'ListenVision Guidance Cycle\n'
        'Detected: ${current.category}\n'
        'Raw detector class: ${current.detection.className}\n'
        'ListenVision category: ${current.category}\n'
        'Confidence: ${(current.detection.confidence * 100).round()}%\n'
        'Position: ${PositionUtils.toReadableText(current.position)}\n'
        'Distance: ${current.distanceMeters == null ? 'unknown' : '${current.distanceMeters!.toStringAsFixed(2)} m'}\n'
        'Proximity: ${ProximityUtils.toReadableText(current.proximity)}\n'
        'Priority score: ${decision.score}\nSelected: yes\n'
        'Audio message: ${audioMessage == null ? 'none' : '"$audioMessage"'}\n'
        'Audio action: $audioAction';
  }

  void report(
    GuidanceDecision? decision, {
    required String audioAction,
    String? audioMessage,
  }) {
    if (!kDebugMode) return;
    final output = cycle(
      decision,
      audioAction: audioAction,
      audioMessage: audioMessage,
    );
    if (output != null) debugPrint(output);
  }
}
