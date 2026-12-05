# ListenVision app guide

Android obstacle-awareness capstone at Sunway University. The live pipeline uses
YOLO/TensorFlow Lite, the rear camera, calibrated distance estimates where available,
rule-based obstacle selection, and concise Android text-to-speech warnings.

## Using ListenVision

- Home starts with the camera off. Select **Start Guidance** and hold the phone
  upright with the rear camera facing the walking direction. **Stop Guidance**
  stops speech and releases the camera and interpreter before another session starts.
- Home links to **Settings** and **Help and commands**. Help describes all supported
  commands, TalkBack use, phone positioning, and the limits of camera detection.
- The four-step introduction plays on the first opening when speech is enabled.
  Complete it or choose Skip to save the outcome. **Replay tutorial** is in Help.
  The tutorial microphone is optional and accepts Skip, Continue, and Replay during one explicitly activated turn.
- ListenVision supplements established mobility aids. Continue to use a cane,
  guide dog, or other established aid. The camera can miss obstacles, and the
  absence of a warning does not establish a clear or safe route.

## Voice commands on Android

Select **Activate voice commands**, wait for the prompt, and say one command:
**Start guidance** (or **Start**), **Stop guidance** (or **Stop**), **Open settings**,
or **Repeat**. Open settings ends active guidance before opening the Settings page.
Repeat recalls the latest approved warning when one exists.

Recognition opens for one microphone-triggered turn. **Cancel voice command**
ends listening. Microphone permission is requested on activation, and obstacle
speech is quiet while listening. Android's on-device recognizer is preferred when
available. The standard Android recognition service can be used as a fallback and
may require a network connection. Service availability depends on the device and
installed language support. The native turn watchdog runs for up to 15 seconds per
attempt. Manual controls and TalkBack are available with recognition disabled.

## Audio and feedback settings

**Choose Android voice** opens the system's native text-to-speech settings.
**Preview speech** plays a sample with speech enabled. Speech rate ranges from
0.25 to 0.75, with a default of 0.5. Android media volume controls warning volume.

Audio guidance, speech rate, voice-command availability, haptics, and Larger text
are saved locally across app openings. Developer mode applies to the current app
session. Opening the app leaves the camera and microphone off. Android text scaling
still applies when the app's Larger text switch is enabled.

Haptic warnings are off by default. When enabled, the app requests a brief Android
haptic for a selected very close obstacle. Its three-second duplicate suppression
is independent of speech cooldown. Hardware and Android settings affect availability.

## Live guidance and diagnostics

Normal guidance shows the rear-camera image, category boxes, the current selected
obstacle and camera health. Keep using an established mobility aid, including when
ListenVision stays silent.

Developer mode adds the recorded executor, smoothed processed FPS, native inference
call time, dropped callbacks, and total app-side processing latency. Expand the
panel to inspect frame timing, counters, the selected obstacle, and audio status.
The corridor and 1.5 m, 3 m and 5 m guides share the camera image bounds and use
provisional Samsung calibration. TTS request acceptance and unattributed platform
events leave audible playback unverified.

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
