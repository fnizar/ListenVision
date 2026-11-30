// CP2 controlled evaluation of distance estimation and obstacle prioritisation.
// Runs the production classes on generated inputs whose true values are known.
// These are simulated-input evaluations, not physical measurements.
// Run from the project root: flutter test evaluation/dart/cp2_evaluation_test.dart
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:listenvision/models/detection.dart';
import 'package:listenvision/models/distance_calibration.dart';
import 'package:listenvision/models/obstacle_observation.dart';
import 'package:listenvision/services/guidance_coordinator.dart';
import 'package:listenvision/services/navigation_zone_service.dart';
import 'package:listenvision/services/tiered_priority_service.dart';
import 'package:listenvision/utils/proximity_utils.dart';

const imageWidth = 480;
const imageHeight = 720; // upright ResolutionPreset.medium frame
final calibration = DistanceCalibration.samsungDefault;
final coordinator = GuidanceCoordinator(calibration: calibration);
final f = calibration.focalLengthPixels;
final ground = calibration.groundCameraHeightMeters!;
final outDir = Directory('evaluation/results/simulated');

String band(double? d) =>
    d == null ? 'unknown' : ProximityUtils.fromDistance(d).name;

void writeCsv(String name, List<String> header, List<List<Object?>> rows) {
  outDir.createSync(recursive: true);
  final lines = [header.join(',')] +
      rows.map((r) => r.map((v) => v is double ? v.toStringAsFixed(4) : '${v ?? ''}').join(',')).toList();
  File('${outDir.path}/$name').writeAsStringSync('${lines.join('\n')}\n');
}

ObstacleObservation observe(Detection d) =>
    coordinator.createObservations([d], DateTime.utc(2026), imageWidth, imageHeight).observations.single;

/// Box whose reference-height estimate equals [distance] when [trueHeight]
/// equals the calibration's reference height.
Detection referenceBox(String label, double trueHeight, double distance,
    {double x = 0.5, double width = 0.2, double confidence = 0.9, double heightScale = 1}) {
  final h = trueHeight * f / distance / imageHeight * heightScale;
  return Detection(className: label, x: x, y: 0.5, width: width, height: math.min(h, 1.0), confidence: confidence);
}

/// Box whose ground-contact estimate equals [distance] for a camera at
/// [cameraHeight] tilted down by [pitchDeg] (0 = level, as the app assumes).
Detection groundBox(String label, double distance,
    {double cameraHeight = 1.2, double pitchDeg = 0, double x = 0.5, double boxHeight = 0.25, double confidence = 0.9}) {
  final angle = math.atan(cameraHeight / distance) - pitchDeg * math.pi / 180;
  final bottom = (0.5 + f * math.tan(angle) / imageHeight).clamp(0.0, 1.0).toDouble();
  final h = math.min(boxHeight, bottom);
  return Detection(className: label, x: x, y: bottom - h / 2, width: 0.2, height: h, confidence: confidence);
}

void main() {
  final distances = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0, 2.5, 3.0, 4.0, 5.0, 7.0, 10.0];

  test('D1 implementation check: exact reference inputs', () {
    final rows = <List<Object?>>[];
    for (final entry in calibration.supportedClassHeights.entries) {
      for (final d in distances) {
        final o = observe(referenceBox(entry.key, entry.value, d));
        // Same object with the box height rounded to whole pixels.
        final px = (entry.value * f / d).roundToDouble();
        final q = observe(Detection(className: entry.key, x: 0.5, y: 0.5, width: 0.2, height: math.min(px / imageHeight, 1.0), confidence: 0.9));
        rows.add([entry.key, d, o.distanceMeters, o.distanceIsUpperBound, q.distanceMeters,
          (q.distanceMeters! - d) / d * 100, band(d), band(o.distanceMeters)]);
      }
    }
    for (final label in ['stairs', 'wall', 'pole']) {
      for (final d in distances.where((d) => d >= 0.75)) {
        final o = observe(groundBox(label, d));
        rows.add([label, d, o.distanceMeters, o.distanceIsUpperBound, '', '', band(d), band(o.distanceMeters)]);
      }
    }
    writeCsv('D1_reference_inputs.csv',
        ['class', 'true_m', 'estimate_m', 'upper_bound_flag', 'estimate_pixel_rounded_m', 'pixel_rounding_error_pct', 'true_band', 'estimated_band'], rows);
  });

  test('D2 sensitivity to real object height differing from the reference', () {
    final cases = {'person': [1.2, 1.5, 1.6, 1.7, 1.8, 1.9], 'chair': [0.75, 0.8, 0.9, 1.0, 1.1], 'car': [1.4, 1.5, 1.8, 2.0], 'door': [1.9, 2.0, 2.1, 2.4]};
    final rows = <List<Object?>>[];
    for (final c in cases.entries) {
      for (final h in c.value) {
        for (final d in [1.0, 1.5, 2.0, 3.0, 5.0]) {
          final o = observe(referenceBox(c.key, h, d));
          rows.add([c.key, h, calibration.supportedClassHeights[c.key], d, o.distanceMeters,
            (o.distanceMeters! - d) / d * 100, band(d), band(o.distanceMeters), band(d) == band(o.distanceMeters)]);
        }
      }
    }
    writeCsv('D2_height_mismatch.csv',
        ['class', 'true_height_m', 'reference_height_m', 'true_m', 'estimate_m', 'error_pct', 'true_band', 'estimated_band', 'band_correct'], rows);
  });

  test('D3 sensitivity to detector box-height error', () {
    final rows = <List<Object?>>[];
    for (final err in [-0.2, -0.1, -0.05, 0.0, 0.05, 0.1, 0.2]) {
      var correct = 0, total = 0, closer = 0, farther = 0;
      for (var d = 0.6; d <= 6.0001; d += 0.1) {
        final o = observe(referenceBox('person', 1.7, d, heightScale: 1 + err));
        final t = TieredPriorityPolicy.proximityTier(ProximityUtils.fromDistance(d));
        final e = TieredPriorityPolicy.proximityTier(o.proximity);
        total++;
        if (t == e) {
          correct++;
        } else if (e > t) {
          closer++;
        } else {
          farther++;
        }
      }
      rows.add([err * 100, total, correct, correct / total * 100, closer, farther]);
    }
    writeCsv('D3_box_error_band_agreement.csv',
        ['box_height_error_pct', 'distances_tested', 'band_correct', 'band_correct_pct', 'reported_too_close', 'reported_too_far'], rows);
  });

  test('D4 ground-contact sensitivity to camera height and tilt', () {
    final rows = <List<Object?>>[];
    for (final h in [1.0, 1.1, 1.2, 1.3, 1.4]) {
      for (final pitch in [-10.0, -5.0, 0.0, 5.0, 10.0]) {
        for (final d in [1.0, 1.5, 2.0, 3.0, 5.0]) {
          final o = observe(groundBox('wall', d, cameraHeight: h, pitchDeg: pitch));
          rows.add([h, pitch, d, o.distanceMeters, o.distanceMeters == null ? '' : (o.distanceMeters! - d) / d * 100,
            band(d), band(o.distanceMeters), band(d) == band(o.distanceMeters)]);
        }
      }
    }
    writeCsv('D4_ground_contact.csv',
        ['true_camera_height_m', 'pitch_down_deg', 'true_m', 'estimate_m', 'error_pct', 'true_band', 'estimated_band', 'band_correct'], rows);
  });

  test('D5 frame-cut boxes are flagged as upper bounds', () {
    final rows = <List<Object?>>[];
    for (final d in [0.25, 0.3, 0.35, 0.4, 0.45, 0.5, 0.6]) {
      final o = observe(referenceBox('person', 1.7, d));
      rows.add([d, o.distanceMeters, o.distanceIsUpperBound, o.distanceMeters! >= d - 1e-9, band(d), band(o.distanceMeters)]);
    }
    writeCsv('D5_frame_cut.csv', ['true_m', 'estimate_m', 'upper_bound_flag', 'true_within_bound', 'true_band', 'estimated_band'], rows);
  });

  test('P1 prioritisation scenarios and P2 robustness to detector noise', () {
    final spec = jsonDecode(File('evaluation/dart/priority_scenarios.json').readAsStringSync()) as Map<String, dynamic>;
    final zones = NavigationZoneService();
    final policies = [const TieredPriorityPolicy(), AdditivePriorityPolicy()];
    final random = math.Random(42);

    Detection build(Map<String, dynamic> o, {double hScale = 1, double dx = 0, double dc = 0}) {
      final label = o['label'] as String;
      final x = ((o['x'] as num).toDouble() + dx).clamp(0.01, 0.99).toDouble();
      final conf = (((o['confidence'] as num?)?.toDouble() ?? 0.9) + dc).clamp(0.01, 1.0).toDouble();
      if (o['unmeasured'] == true) {
        return Detection(className: label, x: x, y: 0.3, width: 0.1, height: 0.2, confidence: conf);
      }
      final d = (o['distance'] as num).toDouble();
      final h = calibration.supportedClassHeights[label];
      if (h == null) return groundBox(label, d, x: x, confidence: conf, boxHeight: 0.25 * hScale);
      return referenceBox(label, h, d, x: x, confidence: conf, heightScale: hScale);
    }

    String? select(PriorityPolicy p, List<Map<String, dynamic>> objs, List<Detection> dets) {
      final batch = coordinator.createObservations(dets, DateTime.utc(2026), imageWidth, imageHeight);
      final eligible = zones.analyze(batch)
          .where((c) => c.relevance == NavigationRelevance.high)
          .map((c) => c.observation)
          .toList();
      final decision = p.selectPriority(eligible);
      if (decision == null) return null;
      final i = dets.indexWhere((d) => identical(d, decision.observation.detection));
      return objs[i]['id'] as String;
    }

    final rows = <List<Object?>>[];
    final robust = <List<Object?>>[];
    for (final s in (spec['scenarios'] as List).cast<Map<String, dynamic>>()) {
      final objs = (s['objects'] as List).cast<Map<String, dynamic>>();
      final accept = (s['accept'] as List).cast<String>();
      for (final p in policies) {
        final dets = objs.map((o) => build(o)).toList();
        final chosen = select(p, objs, dets);
        // Input order must not change the outcome.
        final rev = objs.reversed.toList();
        final chosenRev = select(p, rev, rev.map((o) => build(o)).toList());
        final ok = accept.isEmpty ? chosen == null : accept.contains(chosen);
        final batch = coordinator.createObservations(dets, DateTime.utc(2026), imageWidth, imageHeight);
        final est = batch.observations.map((o) => '${o.category}:${o.distanceMeters?.toStringAsFixed(2) ?? 'na'}').join(' ');
        rows.add([s['id'], '"${s['title']}"', s['basis'], p.name, accept.isEmpty ? 'none' : accept.join('|'), chosen ?? 'none', ok, chosen == chosenRev, est]);
        if (objs.isEmpty) continue;
        var same = 0, okCount = 0;
        const trials = 500;
        for (var t = 0; t < trials; t++) {
          final noisy = objs.map((o) => build(o,
              hScale: 1 + (random.nextDouble() * 0.2 - 0.1),
              dx: random.nextDouble() * 0.06 - 0.03,
              dc: random.nextDouble() * 0.1 - 0.05)).toList();
          final c = select(p, objs, noisy);
          if (c == chosen) same++;
          if (accept.isEmpty ? c == null : accept.contains(c)) okCount++;
        }
        robust.add([s['id'], p.name, trials, same / trials * 100, okCount / trials * 100]);
      }
    }
    writeCsv('P1_priority_scenarios.csv',
        ['scenario', 'title', 'basis', 'policy', 'acceptable', 'selected', 'matches_reference', 'order_invariant', 'estimated_distances'], rows);
    writeCsv('P2_priority_noise_robustness.csv',
        ['scenario', 'policy', 'trials', 'same_selection_pct', 'acceptable_selection_pct'], robust);
  });
}
