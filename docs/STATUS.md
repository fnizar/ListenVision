# ListenVision status

Read this first in every work session. Keep it short: one line per item.

## Done
- Persistent detector isolate, direct tensor input, per-stage timing (prepare, input copy, invoke, decode)
- Model-agnostic detector contract: `lib/models/detector_model.dart` (`DetectorModel.active` selects the model)
- All ten categories mapped in `lib/models/obstacle_category.dart` (with severity tiers)
- Tiered priority rule (proximity > severity > area > confidence) is the app default: `lib/services/tiered_priority_service.dart`; additive rule kept as baseline
- Distance: reference height, ground-contact fallback, upper bound for frame-cut boxes: `lib/services/guidance_coordinator.dart`
- Default calibration `DistanceCalibration.samsungDefault` (focal length 204 px is provisional)
- Spoken low-light, camera-stalled and resumed alerts: `lib/screens/camera_screen.dart`
- Screen kept on while the app is open: `MainActivity.kt`
- CI: pinned Flutter 3.44.9, analysis, tests and separate release APKs on every push (`.github/workflows/flutter-ci.yml`): `listenvision-apk-coco` and `listenvision-apk-yoloe`
- YOLOE-11s (14 prompts, all ten categories) at 320 input, float32, 39 MB: `assets/models/listenvision_yoloe_320.tflite`; select with `--dart-define=DETECTOR=yoloe`

- Phase 2: shared navy/amber theme, Home, Settings and Help, local user preferences, and voice-triggered Settings navigation
- Phase 3: four-step first-launch tutorial, rear-camera guidance layout, and collapsible developer diagnostics with shared preview geometry

## Next
- Phone checklist on Samsung (screen-on, alerts, TalkBack)
- Choose detector: compare both APKs on the phone and on recorded clips (coverage, latency); YOLOE threshold 0.30 is provisional
- Distance measurements at 1/2/3/5 m; refit focal length; update `samsungDefault`
- On-device latency per stage, float32 vs float16
- Staged priority scenes; SUS sessions
- Code freeze 6 Nov, tag `v1.0-cp2`

## Rules
- Do not change the input size, confidence thresholds, NMS, cooldown or UI unless the task says so
- Every change keeps `flutter analyze` and `flutter test` green
