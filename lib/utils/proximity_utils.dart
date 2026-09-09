enum ProximityLevel {
  veryClose,
  nearby,
  far,
}

class ProximityUtils {
  static ProximityLevel fromDistance(double distanceMeters) {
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
    }
  }
}