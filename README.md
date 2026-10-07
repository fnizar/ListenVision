# ListenVision

Android obstacle-awareness FYP application. The live pipeline uses YOLO/TFLite,
canonical obstacle categories, position and calibrated person proximity, rule-based
priority selection, and concise Android TTS warnings.

## Accessible interface

The home screen opens in Ready state without starting the camera. Start Guidance
starts the existing rear-camera pipeline; Stop Guidance stops speech and releases
the camera and interpreter before a new session can start. A current obstacle,
position, proximity, and guidance phrase are shown alongside the camera preview.
TalkBack labels, live state text, high contrast, scalable text, and large manual
controls supplement audio. Guidance pauses when the app is backgrounded.

## Voice commands (Android only)

Tap Activate voice commands and say exactly "Start guidance" or "Stop guidance".
Only a short microphone-triggered session is opened (maximum 15 seconds); warnings
are quiet while listening. Microphone permission is requested only on activation.
Spoken started/stopped confirmations respect the Speech enabled setting.

The native adapter uses Android `createOnDeviceSpeechRecognizer`, requiring
Android 12 / API 31 or later, a compatible installed on-device recognition service,
and an available English (en-US) speech model. Older devices, denied permission,
missing offline models, and recognition errors keep manual controls available.
There is no network recognizer fallback, remote API, API key, or continuous
assistant. Installation or downloading of an English offline model must be done
through the device's speech-service settings. This feature is not implemented for
iOS, desktop, or web.

Reference: https://developer.android.com/reference/android/speech/SpeechRecognizer

## Audio and feedback settings

Speech enabled controls warnings and control confirmations. Speech rate ranges
from 0.25 (slow) to 0.75 (fast), with the existing default of 0.5. Android system
media volume buttons control speech volume; the app does not change system volume.
Preferences are session-only and reset on application restart.

Haptic warning is off by default. When enabled it requests a brief Android system
haptic for the selected very-close obstacle, with duplicate suppression for three
seconds. Android haptic settings and device hardware may disable this feedback.
It is independent of the unchanged three-second TTS repeated-warning cooldown.

## Development verification

### Temporal approval

Observation batches and their existing priority-selected decision feed a dedicated
`TemporalGuidanceService` before audio delivery. It keeps at most three consecutive
processed selections with the same canonical category and horizontal position.
New selections are allowed immediately. Monotonic proximity escalation is
approaching; monotonic de-escalation is moving away and suppresses audio. Stable
selections are stationary and still obey the existing three-second TTS cooldown.
Insufficient, unavailable or inconsistent history is unknown and conservatively
allows the current warning. An empty selection clears history and produces no
warning. Stop, errors and backgrounding also reset the window.

Within one known proximity band, available distance estimates can indicate a
monotonic trend if total change reaches 10%. This is an initial noise heuristic,
not a validated accuracy threshold or a speed estimate. Category/position matching
does not identify a physical object; apparent approach can also reflect camera
motion, detection noise or switching between objects in the same zone.

Risk zones are separate from proximity: far is green, nearby yellow, very close
red, and unavailable proximity unknown. Green is a relative risk label, not proof
that navigation is safe. Confidence is validated without adding a new filtering
threshold. Priority rules, calibration, UI summaries and speech cooldown logic
remain unchanged. Debug logs print semantic temporal changes, not every frame.

Run `dart format` on edited Dart files, `flutter test --concurrency=1`, and targeted
`dart analyze`. There are no new package dependencies. RECORD_AUDIO and the Android
RecognitionService visibility query support the native voice adapter.

On the Samsung device, verify TalkBack focus and labels, enlarged text, start/stop
and permission denial, repeated stop/restart, background/resume, voice commands
with networking disabled, missing English model handling, spoken confirmations,
microphone/audio arbitration, mute and rate settings, system media volume, and
optional urgent haptics. Existing calibration parameters, priority rules and
obstacle categories remain unchanged. The displayed guidance phrase represents
the selected warning, not proof that the device played it audibly.
