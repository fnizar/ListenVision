import 'dart:async';
import 'package:flutter/services.dart';
import '../models/guidance_decision.dart';
import '../utils/proximity_utils.dart';

/// Optional brief urgent feedback, independent of speech and priority rules.
class HapticWarningService {
  final Future<void> Function() _pulse;
  final DateTime Function() _now;
  bool enabled = false;
  String? _lastKey;
  DateTime? _lastAt;

  HapticWarningService({
    Future<void> Function()? pulse,
    DateTime Function()? now,
  }) : _pulse = pulse ?? HapticFeedback.heavyImpact,
       _now = now ?? DateTime.now;

  void submit(GuidanceDecision? decision) {
    if (!enabled ||
        decision == null ||
        decision.observation.proximity != ProximityLevel.veryClose) {
      return;
    }
    final observation = decision.observation;
    final key = '${observation.category}/${observation.position.name}';
    final now = _now();
    if (key == _lastKey &&
        _lastAt != null &&
        now.difference(_lastAt!) < const Duration(seconds: 3)) {
      return;
    }
    _lastKey = key;
    _lastAt = now;
    unawaited(_pulse().catchError((Object _) {}));
  }

  void reset() {
    _lastKey = null;
    _lastAt = null;
  }
}
