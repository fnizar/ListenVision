import '../utils/position_utils.dart';

/// What was detected: an object class, confidence, and postprocessed box in the
/// upright camera image, with letterboxing removed.
/// Coordinates are normalised to [0, 1] so consumers do not depend on camera
/// resolution or preview size. x/y are the centre; width/height are extents.
class Detection {
  final String className;
  final double x;
  final double y;
  final double width;
  final double height;
  final double confidence;

  Detection({
    required this.className,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.confidence,
  });

  HorizontalPosition getHorizontalPosition(double frameWidth) {
    return PositionUtils.getHorizontalPosition(
      centerX: x * frameWidth,
      frameWidth: frameWidth,
    );
  }

  @override
  String toString() {
    return 'Detection('
        'class: $className, '
        'x: ${x.toStringAsFixed(2)}, '
        'y: ${y.toStringAsFixed(2)}, '
        'w: ${width.toStringAsFixed(2)}, '
        'h: ${height.toStringAsFixed(2)}, '
        'confidence: ${confidence.toStringAsFixed(2)}'
        ')';
  }
}
