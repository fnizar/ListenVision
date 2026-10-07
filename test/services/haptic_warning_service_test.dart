import 'package:flutter_test/flutter_test.dart';
import 'package:listenvision/services/haptic_warning_service.dart';
import 'package:listenvision/utils/proximity_utils.dart';
import 'audio_guidance_service_test.dart' show warning;

void main() {
  test('haptics opt in, urgent only, with duplicate suppression', () async {
    var pulses = 0;
    var now = DateTime.utc(2026);
    final haptics = HapticWarningService(
      pulse: () async {
        pulses++;
      },
      now: () => now,
    );
    final urgent = warning(proximity: ProximityLevel.veryClose);
    haptics.submit(urgent);
    expect(pulses, 0);
    haptics.enabled = true;
    haptics.submit(null);
    haptics.submit(warning());
    expect(pulses, 0);
    haptics.submit(urgent);
    haptics.submit(urgent);
    expect(pulses, 1);
    now = now.add(const Duration(seconds: 3));
    haptics.submit(urgent);
    expect(pulses, 2);
    haptics.enabled = false;
    haptics.submit(urgent);
    expect(pulses, 2);
  });
}
