enum HorizontalPosition {
  left,
  center,
  right,
}

class PositionUtils {
  static HorizontalPosition getHorizontalPosition({
    required double centerX,
    required double frameWidth,
  }) {
    final double normalizedX = centerX / frameWidth;

    if (normalizedX < 0.33) {
      return HorizontalPosition.left;
    }

    if (normalizedX > 0.66) {
      return HorizontalPosition.right;
    }

    return HorizontalPosition.center;
  }

  static String toReadableText(HorizontalPosition position) {
    switch (position) {
      case HorizontalPosition.left:
        return 'left';

      case HorizontalPosition.center:
        return 'ahead';

      case HorizontalPosition.right:
        return 'right';
    }
  }
}