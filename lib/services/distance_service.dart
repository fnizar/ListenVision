class DistanceService {
  static double? estimateDistance({
    required double referenceHeightMeters,
    required double focalLengthPixels,
    required double boundingBoxHeightPixels,
  }) {
    if (referenceHeightMeters <= 0 ||
        focalLengthPixels <= 0 ||
        boundingBoxHeightPixels <= 0) {
      return null;
    }

    return (referenceHeightMeters * focalLengthPixels) /
        boundingBoxHeightPixels;
  }
}