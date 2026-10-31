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

  /// Default Samsung profile used by the app. Reference heights are typical
  /// published/standard dimensions (assumptions to be validated by the
  /// measured-distance experiment). Classes without a stable height (stairs,
  /// wall, pole) use the ground-contact method with an assumed chest-height
  /// camera held upright.
  static final samsungDefault = DistanceCalibration(
    identifier: 'samsung-default-v1',
    focalLengthPixels: 204,
    supportedClassHeights: {
      'person': 1.7,
      'chair': 0.9,
      'table': 0.75,
      'dining table': 0.75,
      'car': 1.5,
      'bus': 3.0,
      'truck': 2.5,
      'motorcycle': 1.1,
      'bicycle': 1.0,
      'door': 2.0,
      'glass door': 2.0,
      'trash bin': 1.0,
    },
    groundCameraHeightMeters: 1.2,
  );

  final String identifier;

  /// Camera height above the ground for the ground-contact fallback. Null
  /// disables the fallback (classes without a reference height stay unknown).
  final double? groundCameraHeightMeters;
  final double focalLengthPixels;

  /// Physical reference heights in metres. No class defaults are assumed.
  final Map<String, double> supportedClassHeights;

  DistanceCalibration({
    required this.identifier,
    required this.focalLengthPixels,
    required Map<String, double> supportedClassHeights,
    this.groundCameraHeightMeters,
  }) : supportedClassHeights = Map.unmodifiable(supportedClassHeights) {
    if (identifier.trim().isEmpty ||
        !focalLengthPixels.isFinite ||
        focalLengthPixels <= 0) {
      throw ArgumentError(
        'Calibration requires a name and positive finite focal length.',
      );
    }
    final ground = groundCameraHeightMeters;
    if (ground != null && (!ground.isFinite || ground <= 0)) {
      throw ArgumentError('Ground camera height must be finite and positive.');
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
