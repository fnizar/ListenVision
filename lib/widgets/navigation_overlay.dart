import 'package:flutter/material.dart';
import '../models/detection.dart';
import '../models/guidance_decision.dart';
import '../models/obstacle_observation.dart';
import '../services/navigation_zone_service.dart';
import '../services/temporal_guidance_service.dart';
import '../utils/position_utils.dart';
import '../utils/proximity_utils.dart';
import '../controllers/guidance_controller.dart';

/// Presentation only: delegates corridor and risk classification to services.
class NavigationOverlayStyle {
  static final zones = NavigationZoneService();

  static bool insideCorridor(Detection detection) =>
      zones.classify(centerPixels: detection.x, imageWidth: 1) ==
      NavigationZone.walkingCorridor;

  static bool highlights(ObstacleObservation? observation) =>
      observation != null &&
      observation.category != null &&
      insideCorridor(observation.detection);

  static Color colorFor(ObstacleObservation? observation) {
    if (!highlights(observation)) return Colors.white54;
    return switch (TemporalGuidanceService.riskFor(observation!.proximity)) {
      RiskZone.green => Colors.greenAccent,
      RiskZone.yellow => Colors.yellowAccent,
      RiskZone.red => Colors.redAccent,
      RiskZone.unknown => Colors.white,
    };
  }
}

/// Symbolic camera guides only: image height is not measured ground distance.
/// All guides share the actual corridor bounds, rather than inventing a second
/// trapezoidal walking-path classifier. Boxes and guides use the same canvas.
class NavigationCorridorPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final left = size.width * NavigationOverlayStyle.zones.corridorStart;
    final right = size.width * NavigationOverlayStyle.zones.corridorEnd;
    final bands = [
      (0.45, 0.63, Colors.greenAccent, 'Far'),
      (0.63, 0.80, Colors.yellowAccent, 'Caution'),
      (0.80, 0.97, Colors.redAccent, 'Danger'),
    ];
    for (final (top, bottom, color, label) in bands) {
      final rect = Rect.fromLTRB(
        left,
        size.height * top,
        right,
        size.height * bottom,
      );
      canvas.drawRect(rect, Paint()..color = color.withValues(alpha: 0.07));
      canvas.drawLine(
        rect.topLeft,
        rect.bottomLeft,
        Paint()
          ..color = color
          ..strokeWidth = 3,
      );
      canvas.drawLine(
        rect.topRight,
        rect.bottomRight,
        Paint()
          ..color = color
          ..strokeWidth = 3,
      );
      canvas.drawLine(
        rect.bottomLeft,
        rect.bottomRight,
        Paint()
          ..color = color
          ..strokeWidth = 3,
      );
      final text = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            color: color,
            backgroundColor: Colors.black87,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: rect.width);
      text.paint(canvas, Offset(left + 5, rect.top + 5));
    }
  }

  @override
  bool shouldRepaint(covariant NavigationCorridorPainter oldDelegate) => false;
}

class NavigationWarningBanner extends StatelessWidget {
  final GuidanceDecision? decision;
  const NavigationWarningBanner({super.key, required this.decision});

  @override
  Widget build(BuildContext context) {
    final observation = decision?.observation;
    // Off-corridor selections remain in the backend, but are not UI warnings.
    if (!NavigationOverlayStyle.highlights(observation)) {
      return const SizedBox.shrink();
    }
    final category = observation!.category!;
    final proximity = ProximityUtils.toReadableText(observation.proximity);
    final message =
        '${category[0].toUpperCase()}${category.substring(1)} '
        '${PositionUtils.toReadableText(observation.position)} - '
        '${proximity[0].toUpperCase()}${proximity.substring(1)}';
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.black87,
          border: Border(
            bottom: BorderSide(
              color: NavigationOverlayStyle.colorFor(observation),
              width: 3,
            ),
          ),
        ),
        child: Text(
          message,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}

/// Detailed presentation exists only in the explicitly enabled developer view.
class DeveloperGuidancePanel extends StatelessWidget {
  final GuidanceController controller;
  const DeveloperGuidancePanel({super.key, required this.controller});
  @override
  Widget build(BuildContext context) {
    final observation = controller.decision?.observation;
    return Container(
      color: Colors.black87,
      padding: const EdgeInsets.all(16),
      width: double.infinity,
      child: DefaultTextStyle(
        style: const TextStyle(color: Colors.white, fontSize: 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Developer diagnostics',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text('Object: ${observation?.category ?? 'none'}'),
            Text(
              'Confidence: ${observation == null ? 'unknown' : '${(observation.detection.confidence * 100).round()}%'}',
            ),
            Text(
              'Distance: ${observation?.distanceMeters?.toStringAsFixed(2) ?? 'unknown'} m',
            ),
            Text('Proximity: ${controller.proximityText}'),
            Text(
              'Risk: ${TemporalGuidanceService.riskFor(observation?.proximity ?? ProximityLevel.unknown).name}',
            ),
            Text('Temporal state: ${controller.temporalStateText}'),
            Text(
              'Navigation zone: ${observation == null ? 'unknown' : NavigationOverlayStyle.zones.classify(centerPixels: observation.detection.x, imageWidth: 1).name}',
            ),
            Text('Priority: ${controller.decision?.score ?? 'none'}'),
          ],
        ),
      ),
    );
  }
}
