/// Measured reference-height calibration, not a guarantee of distance accuracy.
/// Focal length must use the same upright image pixel scale as the box height.
/// The caller must ensure the lens, crop, zoom and resolution match calibration.
class DistanceCalibration {
  final String identifier;
  final double focalLengthPixels;

  /// Physical reference heights in metres. No class defaults are assumed.
  final Map<String, double> supportedClassHeights;

  DistanceCalibration({
    required this.identifier,
    required this.focalLengthPixels,
    required Map<String, double> supportedClassHeights,
  }) : supportedClassHeights = Map.unmodifiable(supportedClassHeights) {
    if (identifier.trim().isEmpty ||
        !focalLengthPixels.isFinite ||
        focalLengthPixels <= 0) {
      throw ArgumentError(
        'Calibration requires a name and positive finite focal length.',
      );
    }
    for (final entry in this.supportedClassHeights.entries) {
      if (entry.key.trim().isEmpty ||
          !entry.value.isFinite ||
          entry.value <= 0) {
        throw ArgumentError(
          'Reference heights must be named, finite and positive.',
        );
      }
    }
  }
}
