/// Measured reference-height calibration, not a guarantee of distance accuracy.
/// Focal length must use the same upright image pixel scale as the box height.
/// The caller must ensure the lens, crop, zoom and resolution match calibration.
class DistanceCalibration {
  /// Initial Samsung profile supplied from controlled Android-stream YOLO-box
  /// measurements. Valid only for the camera setup used in those experiments;
  /// 1.7 m is a person reference-height assumption, not every person's height.
  static final samsungPerson = DistanceCalibration(
    identifier: 'samsung-person-initial',
    focalLengthPixels: 204,
    supportedClassHeights: {'person': 1.7},
  );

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
