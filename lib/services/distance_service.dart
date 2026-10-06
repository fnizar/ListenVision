class DistanceService {
  static double? estimateDistance({
    required double referenceHeightMeters,
    required double focalLengthPixels,
    required double boundingBoxHeightPixels,
  }) {
    if (!referenceHeightMeters.isFinite ||
        !focalLengthPixels.isFinite ||
        !boundingBoxHeightPixels.isFinite ||
        referenceHeightMeters <= 0 ||
        focalLengthPixels <= 0 ||
        boundingBoxHeightPixels <= 0) {
      return null;
    }

    // Assumes full visible reference height and matching calibrated pixel scale.
    final distance =
        (referenceHeightMeters * focalLengthPixels) / boundingBoxHeightPixels;
    return distance.isFinite && distance > 0 ? distance : null;
  }
}
