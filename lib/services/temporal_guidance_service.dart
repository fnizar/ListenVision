import 'package:flutter/foundation.dart';
import '../models/guidance_decision.dart';
import '../models/obstacle_observation.dart';
import '../utils/proximity_utils.dart';

enum TemporalMovement { approaching, stationary, movingAway, unknown }

/// An unavailable proximity must never be represented as a safe green zone.
enum RiskZone { green, yellow, red, unknown }

class TemporalGuidanceApproval {
  final GuidanceDecision? decision;
  final TemporalMovement movement;
  final RiskZone risk;
  final bool allowAudio;
  final List<ObstacleObservation> history;

  TemporalGuidanceApproval({
    required this.decision,
    required this.movement,
    required this.risk,
    required this.allowAudio,
    required List<ObstacleObservation> history,
  }) : history = List.unmodifiable(history);

  GuidanceDecision? get approvedDecision => allowAudio ? decision : null;
}

/// Three consecutive selected observations, not physical-object tracking.
/// Category/position switches or missing selections start a new history. A
/// trend can reflect camera motion, box noise or different objects in one zone.
/// Priority selection, calibration and speech cooldown remain external.
class TemporalGuidanceService {
  final List<ObstacleObservation> _history = [];
  String? _key;
  String? _lastLog;

  static RiskZone riskFor(ProximityLevel proximity) => switch (proximity) {
    ProximityLevel.far => RiskZone.green,
    ProximityLevel.nearby => RiskZone.yellow,
    ProximityLevel.veryClose => RiskZone.red,
    ProximityLevel.unknown => RiskZone.unknown,
  };

  TemporalGuidanceApproval evaluate(
    ObstacleObservationBatch batch,
    GuidanceDecision? decision,
  ) {
    final current = decision?.observation;
    // Reject mismatched selections and invalid confidence rather than inventing
    // evidence. The live priority service normally guarantees valid selections.
    if (current == null ||
        !batch.observations.contains(current) ||
        current.category == null ||
        !current.detection.confidence.isFinite ||
        current.detection.confidence < 0 ||
        current.detection.confidence > 1) {
      reset();
      return _result(null, TemporalMovement.unknown, false);
    }
    final key = '${current.category}/${current.position.name}';
    final isNew = _key != key;
    if (isNew) _history.clear();
    _key = key;
    _history.add(current);
    if (_history.length > 3) _history.removeAt(0);
    final movement = _movement();
    // Unknown history remains conservative: do not delay a new/urgent warning.
    // Stationary frames still pass through the existing TTS cooldown policy.
    return _result(
      decision,
      movement,
      isNew || movement != TemporalMovement.movingAway,
    );
  }

  TemporalMovement _movement() {
    if (_history.length < 3) return TemporalMovement.unknown;
    final levels = _history
        .map(
          (item) => switch (item.proximity) {
            ProximityLevel.far => 0,
            ProximityLevel.nearby => 1,
            ProximityLevel.veryClose => 2,
            ProximityLevel.unknown => null,
          },
        )
        .toList();
    if (levels.any((value) => value == null)) return TemporalMovement.unknown;
    final a = levels[0]!;
    final b = levels[1]!;
    final c = levels[2]!;
    if (a <= b && b <= c && a < c) return TemporalMovement.approaching;
    if (a >= b && b >= c && a > c) return TemporalMovement.movingAway;
    if (a != b || b != c) return TemporalMovement.unknown;

    // Within one proximity band, use only available measured estimates. A
    // monotonic total change of at least 10% is an initial noise heuristic,
    // not a velocity estimate or an empirically validated accuracy threshold.
    final distances = _history.map((item) => item.distanceMeters).toList();
    if (distances.every(
      (value) => value != null && value.isFinite && value > 0,
    )) {
      final first = distances[0]!;
      final middle = distances[1]!;
      final last = distances[2]!;
      if ((last - first).abs() / first >= 0.1) {
        if (first >= middle && middle >= last) {
          return TemporalMovement.approaching;
        }
        if (first <= middle && middle <= last) {
          return TemporalMovement.movingAway;
        }
        return TemporalMovement.unknown;
      }
    }
    return TemporalMovement.stationary;
  }

  TemporalGuidanceApproval _result(
    GuidanceDecision? decision,
    TemporalMovement movement,
    bool allowAudio,
  ) {
    final result = TemporalGuidanceApproval(
      decision: decision,
      movement: movement,
      risk: riskFor(decision?.observation.proximity ?? ProximityLevel.unknown),
      allowAudio: allowAudio,
      history: _history,
    );
    if (kDebugMode) {
      final state =
          '${decision?.observation.category}/${decision?.observation.position.name}/'
          '${movement.name}/${result.risk.name}/$allowAudio';
      if (state != _lastLog) {
        _lastLog = state;
        debugPrint(
          'Temporal Guidance:\n'
          'Obstacle: ${decision?.observation.category ?? 'none'}\n'
          'History: ${_history.map((item) => ProximityUtils.toReadableText(item.proximity)).join(' → ')}\n'
          'State: ${movement == TemporalMovement.movingAway ? 'moving away' : movement.name}\n'
          'Risk: ${result.risk.name.toUpperCase()}\n'
          'Audio: ${allowAudio ? 'allowed' : 'suppressed'}',
        );
      }
    }
    return result;
  }

  void reset() {
    _history.clear();
    _key = null;
  }
}
