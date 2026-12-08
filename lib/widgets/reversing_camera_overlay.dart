import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/detection.dart';
import '../models/distance_calibration.dart';
import '../models/obstacle_observation.dart';
import '../theme/listenvision_theme.dart';
import '../utils/proximity_utils.dart';

Color proximityColor(ProximityLevel level) => switch (level) {
  ProximityLevel.veryClose => ListenVisionColors.veryClose,
  ProximityLevel.nearby => ListenVisionColors.nearby,
  ProximityLevel.far => ListenVisionColors.far,
  ProximityLevel.unknown => ListenVisionColors.unknown,
};

/// Converts one upright image into a fitted preview rect. The camera texture
/// and every normalised overlay coordinate use this rect.
class CameraViewport extends StatelessWidget {
  const CameraViewport({
    super.key,
    required this.preview,
    required this.imageAspectRatio,
    required this.overlay,
  });

  final Widget preview;
  final double imageAspectRatio;
  final ReversingCameraPainter Function(Rect imageRect) overlay;

  static Rect fit(Size viewport, double imageAspectRatio) {
    final sizes = applyBoxFit(
      BoxFit.contain,
      Size(imageAspectRatio, 1),
      viewport,
    );
    return Alignment.center.inscribe(sizes.destination, Offset.zero & viewport);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, constraints) {
      final imageRect = fit(constraints.biggest, imageAspectRatio);
      if (imageRect.isEmpty) return const SizedBox.expand();
      return ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fromRect(rect: imageRect, child: preview),
            IgnorePointer(child: CustomPaint(painter: overlay(imageRect))),
          ],
        ),
      );
    },
  );
}

class ReversingCameraPainter extends CustomPainter {
  const ReversingCameraPainter({
    required this.imageRect,
    required this.boxes,
    required this.observations,
    required this.selected,
    required this.calibration,
    required this.imageHeightPixels,
    required this.showGuides,
    this.textScaler = TextScaler.noScaling,
    this.labelFontFamily,
    this.corridorStart = 0.3,
    this.corridorEnd = 0.7,
  });

  final Rect imageRect;
  final List<Detection> boxes;
  final List<ObstacleObservation> observations;
  final ObstacleObservation? selected;
  final DistanceCalibration calibration;
  final int imageHeightPixels;
  final bool showGuides;
  final TextScaler textScaler;
  final String? labelFontFamily;
  final double corridorStart, corridorEnd;

  /// Ground-contact geometry in the original upright image pixel scale.
  double? groundRow(double metres) {
    final cameraHeight = calibration.groundCameraHeightMeters;
    if (cameraHeight == null || imageHeightPixels <= 0) return null;
    return 0.5 +
        cameraHeight *
            calibration.focalLengthPixels /
            metres /
            imageHeightPixels;
  }

  Offset project(double x, double y) => Offset(
    imageRect.left + x * imageRect.width,
    imageRect.top + y * imageRect.height,
  );

  Rect boxRect(Detection detection) => Rect.fromCenter(
    center: project(detection.x, detection.y),
    width: detection.width * imageRect.width,
    height: detection.height * imageRect.height,
  );

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(imageRect);
    final guideLabels = showGuides
        ? _guides(canvas)
        : const <(String, Offset, bool)>[];
    final byDetection = {for (final o in observations) o.detection: o};
    for (final detection in boxes) {
      if (identical(detection, selected?.detection)) continue;
      _box(canvas, detection, byDetection[detection], false);
    }
    for (final (label, anchor, alignRight) in guideLabels) {
      _label(canvas, label, anchor, alignRight: alignRight);
    }
    if (selected case final obstacle?) {
      _box(canvas, obstacle.detection, obstacle, true);
    }
    canvas.restore();
  }

  List<(String, Offset, bool)> _guides(Canvas canvas) {
    final labels = <(String, Offset, bool)>[];
    const guides = [
      (1.5, '1.5 m', ListenVisionColors.veryClose),
      (3.0, '3 m', ListenVisionColors.nearby),
      (5.0, '5 m', ListenVisionColors.far),
    ];
    // Floor view: shade the strip of ground between each pair of guide
    // distances (very close / nearby / far), and run the walking-path edges
    // only along that strip. Drawn this way the guides read as zones lying on
    // the floor, like a reversing-camera overlay, instead of a vertical ruler
    // that looks as if it were measuring the height of whatever is in frame.
    final nearRow = groundRow(1.5);
    final midRow = groundRow(3.0);
    final farRow = groundRow(5.0);
    var floorTop = imageRect.top;
    if (nearRow != null && midRow != null && farRow != null) {
      void zone(double nearer, double farther, Color color) {
        final top = farther.clamp(0.0, 1.0).toDouble();
        final bottom = nearer.clamp(0.0, 1.0).toDouble();
        if (bottom <= top) return;
        canvas.drawRect(
          Rect.fromPoints(
            project(corridorStart, top),
            project(corridorEnd, bottom),
          ),
          Paint()..color = color.withValues(alpha: 0.16),
        );
      }

      zone(1.0, nearRow, ListenVisionColors.veryClose);
      zone(nearRow, midRow, ListenVisionColors.nearby);
      zone(midRow, farRow, ListenVisionColors.far);
      floorTop = project(0, farRow.clamp(0.0, 1.0).toDouble()).dy;
    }
    for (final boundary in [corridorStart, corridorEnd]) {
      final x = project(boundary, 0).dx;
      for (var y = floorTop; y < imageRect.bottom; y += 12) {
        _line(
          canvas,
          Offset(x, y),
          Offset(x, math.min(y + 6, imageRect.bottom)),
          ListenVisionColors.text,
          1.5,
        );
      }
    }
    for (final (distance, label, color) in guides) {
      final row = groundRow(distance);
      if (row == null || row < 0 || row >= 1) continue;
      final left = project(corridorStart, row);
      final right = project(corridorEnd, row);
      _line(canvas, left, right, color, 2.5);
      for (final end in [left, right]) {
        _line(canvas, end, end.translate(0, 6), color, 2.5);
      }
      if (distance == 3.0) {
        labels.add((label, left.translate(-6, 1), true));
      } else {
        labels.add((label, right.translate(6, 1), false));
      }
    }
    return labels;
  }

  void _line(
    Canvas canvas,
    Offset start,
    Offset end,
    Color color,
    double width,
  ) {
    canvas.drawLine(
      start,
      end,
      Paint()
        ..color = ListenVisionColors.background
        ..strokeWidth = width + 2
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      start,
      end,
      Paint()
        ..color = color
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round,
    );
  }

  void _box(
    Canvas canvas,
    Detection detection,
    ObstacleObservation? observation,
    bool isSelected,
  ) {
    final rect = boxRect(detection);
    final rounded = RRect.fromRectAndRadius(rect, const Radius.circular(6));
    final color = isSelected
        ? ListenVisionColors.amber
        : showGuides
        ? proximityColor(
            observation?.proximity ?? ProximityLevel.unknown,
          ).withValues(alpha: 0.75)
        : ListenVisionColors.secondaryText;
    final width = isSelected ? 3.5 : 1.4;
    canvas.drawRRect(
      rounded,
      Paint()
        ..color = ListenVisionColors.background
        ..style = PaintingStyle.stroke
        ..strokeWidth = width + 2,
    );
    canvas.drawRRect(
      rounded,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width,
    );
    final name = observation?.category ?? detection.className;
    _label(canvas, name, rect.topLeft, selected: isSelected);
  }

  void _label(
    Canvas canvas,
    String label,
    Offset anchor, {
    bool selected = false,
    bool alignRight = false,
  }) {
    const padding = 5.0;
    final markerWidth = selected ? 8.0 : 0.0;
    if (imageRect.width <= 2 * padding + markerWidth) return;
    final text = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: selected
              ? ListenVisionColors.background
              : ListenVisionColors.text,
          fontSize: 12,
          fontFamily: labelFontFamily,
          fontWeight: FontWeight.w600,
        ),
      ),
      textScaler: textScaler,
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: imageRect.width - 2 * padding - markerWidth);
    final width = text.width + 2 * padding + markerWidth;
    final height = text.height + padding;
    final x = (anchor.dx - (alignRight ? width : 0)).clamp(
      imageRect.left,
      imageRect.right - width,
    );
    final y = (anchor.dy - height)
        .clamp(
          imageRect.top,
          math.max(imageRect.top, imageRect.bottom - height),
        )
        .toDouble();
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, width, height),
        const Radius.circular(4),
      ),
      Paint()
        ..color = selected
            ? ListenVisionColors.amber
            : ListenVisionColors.background,
    );
    if (selected) {
      canvas.drawCircle(
        Offset(x + padding + 2, y + height / 2),
        2,
        Paint()..color = ListenVisionColors.background,
      );
    }
    text.paint(canvas, Offset(x + padding + markerWidth, y + padding / 2));
    text.dispose();
  }

  @override
  bool shouldRepaint(covariant ReversingCameraPainter oldDelegate) =>
      oldDelegate.imageRect != imageRect ||
      oldDelegate.boxes != boxes ||
      oldDelegate.observations != observations ||
      oldDelegate.selected != selected ||
      oldDelegate.showGuides != showGuides ||
      oldDelegate.calibration != calibration ||
      oldDelegate.imageHeightPixels != imageHeightPixels ||
      oldDelegate.textScaler != textScaler ||
      oldDelegate.labelFontFamily != labelFontFamily ||
      oldDelegate.corridorStart != corridorStart ||
      oldDelegate.corridorEnd != corridorEnd;
}
