enum ProximityLevel {
  veryClose,
  nearby,
  far,

  /// Proximity cannot be determined from an available, usable distance estimate.
  unknown,
}

class ProximityUtils {
  static ProximityLevel fromDistance(double distanceMeters) {
    if (!distanceMeters.isFinite || distanceMeters <= 0) {
      return ProximityLevel.unknown;
    }
    if (distanceMeters <= 1.5) {
      return ProximityLevel.veryClose;
    }

    if (distanceMeters <= 3.0) {
      return ProximityLevel.nearby;
    }

    return ProximityLevel.far;
  }

  static String toReadableText(ProximityLevel level) {
    switch (level) {
      case ProximityLevel.veryClose:
        return 'very close';

      case ProximityLevel.nearby:
        return 'nearby';

      case ProximityLevel.far:
        return 'far';
      case ProximityLevel.unknown:
        return 'unknown';
    }
  }
}
