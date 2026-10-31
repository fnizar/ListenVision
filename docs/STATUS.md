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
- CI: analysis, tests and release APK on every push (`.github/workflows/flutter-ci.yml`)

## Next
- Phone checklist on Samsung (screen-on, alerts, TalkBack)
- Choose detector: COCO vs open-vocabulary on recorded clips; then set `DetectorModel.active`
- Distance measurements at 1/2/3/5 m; refit focal length; update `samsungDefault`
- On-device latency per stage, float32 vs float16
- Staged priority scenes; SUS sessions
- Code freeze 6 Nov, tag `v1.0-cp2`

## Rules
- Do not change the input size, confidence thresholds, NMS, cooldown or UI unless the task says so
- Every change keeps `flutter analyze` and `flutter test` green
