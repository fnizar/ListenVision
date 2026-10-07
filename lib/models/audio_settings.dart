/// Session audio preferences. Android media volume remains user controlled.
class AudioSettings {
  final bool speechEnabled;
  final double speechRate;

  AudioSettings({this.speechEnabled = true, this.speechRate = 0.5}) {
    if (!speechRate.isFinite || speechRate < 0.25 || speechRate > 0.75) {
      throw ArgumentError('Speech rate must be between 0.25 and 0.75.');
    }
  }

  AudioSettings copyWith({bool? speechEnabled, double? speechRate}) =>
      AudioSettings(
        speechEnabled: speechEnabled ?? this.speechEnabled,
        speechRate: speechRate ?? this.speechRate,
      );
}
