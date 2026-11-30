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
- CP2 evaluation on 877153c, 30 Nov (status page: `evaluation/README.md`): 158/158 tests; simulated priority tiered 22/22 vs additive 19/22
- Phone YOLOE (NNAPI): 2.8 FPS processed, 300 ms inference, 310 ms total latency, 90% camera frames dropped, ~2.8 of 8 cores
- Phone COCO (NNAPI): 2.9 FPS processed, 262 ms inference, 297 ms total latency, 91% camera frames dropped
- Battery, YOLOE, 20 min unplugged: 100%→83%, mean −1457 mA; thermal status 3 (severe) after ~4 min
- Camera block: low-light warning shown; camera-stalled alert not triggered (camera privacy sends black frames)

## Next
- Push 877153c to GitHub (it exists only in this local folder)
- Re-run offline YOLOE detection on the 40 MB model in the APK (`2b39cc22…`)
- Thermal load: severe status within minutes of guidance; detection runs at about 3 FPS
- Phone checklist on Samsung (screen-on, alerts, TalkBack)
- Choose detector: compare both APKs on the phone and on recorded clips (coverage, latency); YOLOE threshold 0.30 is provisional
- Distance measurements at 1/2/3/5 m; refit focal length; update `samsungDefault`
- On-device latency per stage, float32 vs float16
- Staged priority scenes; SUS sessions
- Code freeze 6 Nov, tag `v1.0-cp2`

## Rules
- Do not change the input size, confidence thresholds, NMS, cooldown or UI unless the task says so
- Every change keeps `flutter analyze` and `flutter test` green
