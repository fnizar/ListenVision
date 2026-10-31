import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../controllers/guidance_controller.dart';
import '../models/detection.dart';
import '../models/distance_calibration.dart';
import '../models/obstacle_observation.dart';
import '../utils/position_utils.dart';
import '../utils/proximity_utils.dart';

/// Colours shared by the overlay and the readout: red = very close,
/// amber = nearby, green = far, grey = distance unknown.
Color proximityColor(ProximityLevel level) => switch (level) {
  ProximityLevel.veryClose => const Color(0xFFFF3B30),
  ProximityLevel.nearby => const Color(0xFFFFCC00),
  ProximityLevel.far => const Color(0xFF34C759),
  ProximityLevel.unknown => const Color(0xFFB0B0B0),
};

/// Developer-mode overlay in the style of a car reversing camera.
///
/// The coloured distance lines are not decoration: each is drawn on the image
/// row where an object standing on the ground at that distance would touch
/// it, using the same ground-contact geometry as distance estimation
/// (row = centre + C x f / d). They are therefore only as accurate as the
/// calibration and the upright-phone assumption. The corridor lines are the
/// actual image-space filter used to choose which obstacles may be spoken.
class ReversingCameraPainter extends CustomPainter {
  final List<Detection> boxes;
  final List<ObstacleObservation> observations;
  final ObstacleObservation? selected;
  final DistanceCalibration calibration;
  final int imageHeightPixels;
  final double corridorStart, corridorEnd;

  ReversingCameraPainter({
    required this.boxes,
    required this.observations,
    required this.selected,
    required this.calibration,
    required this.imageHeightPixels,
    this.corridorStart = 0.3,
    this.corridorEnd = 0.7,
  });

  /// Normalised image row (0 top, 1 bottom) of the ground at [metres].
  double? groundRow(double metres) {
    final camera = calibration.groundCameraHeightMeters;
    if (camera == null || imageHeightPixels <= 0) return null;
    return 0.5 +
        camera * calibration.focalLengthPixels / metres / imageHeightPixels;
  }

  @override
  void paint(Canvas canvas, Size size) {
    _paintGuides(canvas, size);
    final byDetection = {for (final o in observations) o.detection: o};
    for (final detection in boxes) {
      _paintBox(canvas, size, detection, byDetection[detection]);
    }
  }

  void _paintGuides(Canvas canvas, Size size) {
    final left = size.width * corridorStart;
    final right = size.width * corridorEnd;
    // Zones from the bottom of the frame up to each boundary.
    const bands = [
      (1.5, ProximityLevel.veryClose, '1.5 m'),
      (3.0, ProximityLevel.nearby, '3 m'),
      (5.0, ProximityLevel.far, '5 m'),
    ];
    var lower = size.height;
    for (final (metres, level, label) in bands) {
      final row = groundRow(metres);
      if (row == null || row >= 1) continue;
      final y = row * size.height;
      final color = proximityColor(level);
      canvas.drawRect(
        Rect.fromLTRB(left, y, right, lower),
        Paint()..color = color.withValues(alpha: 0.10),
      );
      // Guide line with short end ticks, like parking-assist markings.
      final stroke = Paint()
        ..color = color
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(left, y), Offset(right, y), stroke);
      canvas.drawLine(Offset(left, y), Offset(left, y + 18), stroke);
      canvas.drawLine(Offset(right, y), Offset(right, y + 18), stroke);
      _label(canvas, label, Offset(right + 6, y - 12), color, 15);
      lower = y;
    }
    // The real corridor filter: dashed vertical lines.
    final dash = Paint()
      ..color = Colors.white70
      ..strokeWidth = 2;
    for (final x in [left, right]) {
      for (var y = 0.0; y < size.height; y += 18) {
        canvas.drawLine(Offset(x, y), Offset(x, y + 9), dash);
      }
    }
    // Horizon row assumed by the ground-contact method.
    final horizon = Paint()
      ..color = Colors.white38
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(0, size.height / 2),
      Offset(size.width, size.height / 2),
      horizon,
    );
    _label(canvas, 'horizon', Offset(6, size.height / 2 - 18), Colors.white54,
        12);
  }

  void _paintBox(
    Canvas canvas,
    Size size,
    Detection detection,
    ObstacleObservation? observation,
  ) {
    final level = observation?.proximity ?? ProximityLevel.unknown;
    final color = proximityColor(level);
    final isSelected = observation != null && identical(observation, selected);
    final inCorridor =
        detection.x >= corridorStart && detection.x <= corridorEnd;
    final rect = Rect.fromCenter(
      center: Offset(detection.x * size.width, detection.y * size.height),
      width: detection.width * size.width,
      height: detection.height * size.height,
    );
    final outline = Paint()
      ..color = inCorridor ? color : color.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = isSelected ? 7 : (inCorridor ? 3 : 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(6)),
      outline,
    );
    final distance = observation?.distanceMeters;
    final method = switch (observation?.distanceMethod) {
      DistanceMethod.referenceHeight => 'H',
      DistanceMethod.groundContact => 'G',
      _ => '',
    };
    final distanceText = distance == null
        ? '? m'
        : '${observation!.distanceIsUpperBound ? '≤' : ''}'
              '${distance.toStringAsFixed(1)} m $method';
    final name = observation?.category ?? detection.className;
    final label =
        '${isSelected ? '▶ ' : ''}$name  $distanceText  '
        '${(detection.confidence * 100).round()}%';
    final painter = _text(label, Colors.black, 15, bold: true);
    final x = rect.left
        .clamp(0.0, math.max(0.0, size.width - painter.width - 10))
        .toDouble();
    final y = math.max(0.0, rect.top - painter.height - 8);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, painter.width + 10, painter.height + 6),
        const Radius.circular(4),
      ),
      Paint()..color = inCorridor ? color : color.withValues(alpha: 0.7),
    );
    painter.paint(canvas, Offset(x + 5, y + 3));
  }

  static TextPainter _text(
    String text,
    Color color,
    double size, {
    bool bold = false,
  }) => TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        color: color,
        fontSize: size,
        fontWeight: bold ? FontWeight.bold : FontWeight.w500,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  static void _label(
    Canvas canvas,
    String text,
    Offset at,
    Color color,
    double size,
  ) {
    final painter = _text(text, color, size, bold: true);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(at.dx - 3, at.dy - 1, painter.width + 6,
            painter.height + 2),
        const Radius.circular(3),
      ),
      Paint()..color = Colors.black54,
    );
    painter.paint(canvas, at);
  }

  @override
  bool shouldRepaint(covariant ReversingCameraPainter old) =>
      old.boxes != boxes ||
      old.observations != observations ||
      old.selected != selected ||
      old.imageHeightPixels != imageHeightPixels;
}

/// Compact developer readout: the numbers a screenshot needs for the report.
class DeveloperReadout extends StatelessWidget {
  final GuidanceController controller;
  const DeveloperReadout({super.key, required this.controller});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller.diagnostics,
    builder: (context, _) {
      final d = controller.diagnostics;
      final frame = d.latestFrame;
      final selected = frame?.decision?.observation;
      String ms(int? us) => us == null ? '–' : (us / 1000).toStringAsFixed(0);
      final dropped = d.receivedFrames == 0
          ? 0
          : (100 * d.droppedFrames / d.receivedFrames).round();
      final status = selected == null
          ? 'No obstacle in corridor'
          : '${selected.category} '
                '${PositionUtils.toReadableText(selected.position)}, '
                '${ProximityUtils.toReadableText(selected.proximity)}';
      final audio = frame == null || frame.audioEvents.isEmpty
          ? frame?.suppressionReason ?? '–'
          : frame.audioEvents.last.status;
      return ExcludeSemantics(
        child: Container(
          margin: const EdgeInsets.all(8),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(12),
            border: Border(
              left: BorderSide(
                color: proximityColor(
                  selected?.proximity ?? ProximityLevel.unknown,
                ),
                width: 5,
              ),
            ),
          ),
          child: DefaultTextStyle(
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  status,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${d.modelId} · ${d.executor.toUpperCase()} · '
                  '${d.framesPerSecond?.toStringAsFixed(1) ?? '–'} fps · '
                  'luma ${d.meanLuminance?.round() ?? '–'}',
                ),
                Text(
                  'ms  prep ${ms(frame?.preprocessingUs)} · '
                  'infer ${ms(frame?.inferenceCallUs)} · '
                  'decode ${ms(frame?.postprocessingUs)} · '
                  'total ${ms(frame?.totalUs)}',
                ),
                Text(
                  'frames ${d.processedFrames}/${d.receivedFrames} '
                  '($dropped% dropped) · objects '
                  '${frame?.detectionCount ?? '–'} · '
                  '${frame?.temporalState ?? '–'} · audio $audio',
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// Static key explaining the overlay, for screenshots in the report.
class ReversingCameraLegend extends StatelessWidget {
  const ReversingCameraLegend({super.key});

  @override
  Widget build(BuildContext context) {
    Widget chip(Color color, String text) => Padding(
      padding: const EdgeInsets.only(right: 10),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 12, height: 12, color: color),
          const SizedBox(width: 4),
          Text(text),
        ],
      ),
    );
    return ExcludeSemantics(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 8),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(8),
        ),
        child: DefaultTextStyle(
          style: const TextStyle(color: Colors.white, fontSize: 12),
          child: Wrap(
            runSpacing: 4,
            children: [
              chip(proximityColor(ProximityLevel.veryClose), '≤1.5 m'),
              chip(proximityColor(ProximityLevel.nearby), '≤3 m'),
              chip(proximityColor(ProximityLevel.far), '>3 m'),
              chip(proximityColor(ProximityLevel.unknown), 'unknown'),
              const Text('▶ spoken · H height · G ground · ≤ upper bound'),
            ],
          ),
        ),
      ),
    );
  }
}
