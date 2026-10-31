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

  /// Flat-ground pinhole estimate from where an object meets the ground.
  ///
  /// Assumes the camera is held upright at [cameraHeightMeters] with a
  /// horizontal optical axis, so the horizon lies on the image centre row.
  /// [pixelsBelowCentre] is the box bottom's distance below that row.
  /// Returns null at or above the horizon, where the ground is not visible.
  static double? estimateGroundDistance({
    required double cameraHeightMeters,
    required double focalLengthPixels,
    required double pixelsBelowCentre,
  }) {
    if (!cameraHeightMeters.isFinite ||
        !focalLengthPixels.isFinite ||
        !pixelsBelowCentre.isFinite ||
        cameraHeightMeters <= 0 ||
        focalLengthPixels <= 0 ||
        pixelsBelowCentre <= 0) {
      return null;
    }
    final distance = cameraHeightMeters * focalLengthPixels / pixelsBelowCentre;
    return distance.isFinite && distance > 0 ? distance : null;
  }
}
