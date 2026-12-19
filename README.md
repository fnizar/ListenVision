<div align="center">

# ListenVision

**One prioritised spoken warning from a phone camera.**<br>
On-device obstacle detection for blind and low-vision users. No additional hardware or cloud inference required.

![Flutter](https://img.shields.io/badge/Flutter-3.44-02569B?logo=flutter&logoColor=white)
![Android](https://img.shields.io/badge/Android-7.0%2B-3DDC84?logo=android&logoColor=white)
![TensorFlow Lite](https://img.shields.io/badge/TensorFlow%20Lite-on--device-FF6F00?logo=tensorflow&logoColor=white)
![CP2 tests](https://img.shields.io/badge/CP2%20baseline-158%20tests-2ea44f)
![Detection](https://img.shields.io/badge/detection-offline-0e1320)

<br>

<img src="docs/images/spark-home.webp" width="220" alt="Redesigned home screen with Start Guidance">
&nbsp;&nbsp;
<img src="docs/images/spark-user-chair.webp" width="220" alt="User Mode selecting a chair with a yellow outline and warning">
&nbsp;&nbsp;
<img src="docs/images/spark-user-door.webp" width="220" alt="User Mode selecting a door with a very-close warning">

<sub>Real phone screenshots of the redesigned SPARK demo build: Home, chair detection and door detection.</sub>

</div>

---

> [!IMPORTANT]
> ListenVision **supplements** a white cane, guide dog or other mobility aid. It never replaces one.
> The camera can miss obstacles, so silence never means the way is clear.

## Final demo interface

> [!NOTE]
> These December 2026 phone captures show the redesigned demo APK. The updated application source has not yet been pushed to this repository. The `main` branch still contains the earlier CP2 implementation; screenshots below document the newer build, not a reproducible build of the currently published source.

| User Mode | Speech and voice settings | Accessibility and diagnostics |
| :---: | :---: | :---: |
| <img src="docs/images/spark-user-table.webp" width="220" alt="User Mode selecting a table"> | <img src="docs/images/spark-settings.webp" width="220" alt="Voice selection, speech preview and speech-rate controls"> | <img src="docs/images/spark-accessibility.webp" width="220" alt="Haptics, larger text and Developer Mode settings"> |

- **User Mode:** a high-contrast navy and yellow interface, live camera, the selected obstacle outlined in yellow, a concise warning banner and prominent Stop Guidance control.
- **Developer Mode:** proximity-coloured detections, dashed off-corridor boxes, estimated floor bands at 1.5 m and 3 m, detection count and processing time, plus a View details panel with diagnostics. The developer-mode photo for the redesigned build is pending; the [earlier CP2 diagnostics screenshot](docs/images/screen-developer.png) is historical evidence.
- **Settings and Help:** speech rate, Android voice selection, spoken guidance, optional haptic warnings, larger text, developer diagnostics and mobility-aid guidance.

## Why ListenVision

Most camera-based aids read out everything they see, and a long list of objects is hard to act on while walking.
ListenVision does the opposite. It picks **the single obstacle that matters most** and says it in a few words,
such as *"Chair ahead, very close"*.

- 🎯 **One warning, not a list.** A tiered priority rule picks one obstacle at a time.
- 📏 **Knows roughly how far.** Each warning carries a distance band: very close (≤ 1.5 m), nearby (≤ 3 m) or far.
- 🚶 **Watches your path.** Objects outside the walking corridor stay quiet.
- 🗂️ **Ten obstacle types:** stairs, vehicles, doors, people, poles, bicycles, walls, chairs, tables and bins.
- 📴 **On-device obstacle detection.** TensorFlow Lite runs on the phone (NNAPI requested); core detection and guidance do not require internet. Android voice-command recognition may fall back to a network-dependent service.
- 🎙️ **Hands-free.** Say *Start guidance*, *Stop guidance*, *Open settings* or *Repeat*.
- ♿ **Accessible by design.** It works with TalkBack, has a larger-text option, a spoken tutorial and optional haptic alerts.
- 🛡️ **Says when it can't see.** Low-light and camera-stalled alerts tell you when the camera can't be trusted.

## How it works

```mermaid
flowchart LR
    A[📷 Rear camera] --> B[Detector<br>YOLO on TFLite]
    B --> C[Map labels to<br>10 categories]
    C --> D[Estimate distance<br>and position]
    D --> E{Tiered priority<br>rule}
    E --> F[Repeat and<br>timing checks]
    F --> G[🔊 One spoken<br>warning]
```

1. **Detect.** A YOLO model on TensorFlow Lite runs in a background isolate on the camera frames.
2. **Categorise.** Raw labels are mapped to ten guidance categories. Anything else is ignored.
3. **Locate.** Distance comes from the object's typical real-world height, or from where it touches the ground.
   Boxes cut off by the frame edge are reported as an upper bound. Position is *left*, *ahead* or *right*,
   and objects outside the walking corridor are dropped.
4. **Prioritise.** One obstacle wins, compared in this order:

   | Order | Criterion | Example |
   |---|---|---|
   | 1 | **Proximity band** | a very close chair beats a nearby car |
   | 2 | **Severity tier** | stairs and vehicles (high) beat doors, people, poles and bicycles (medium), which beat walls, chairs, tables and bins (low) |
   | 3 | **Box area** | the bigger object in view |
   | 4 | **Confidence** | the surer detection |

5. **Speak.** The same warning repeats at most every 3 s. A different warning waits 2 s unless it is more urgent.
   An obstacle that is moving away doesn't trigger a new warning.

Two detectors ship in the app: **YOLOE-11s** (open vocabulary, all ten categories, selected for the demo using `--dart-define=DETECTOR=yoloe`) and
**YOLOv8n** (COCO classes, the compile-time default when the flag is omitted). You choose one at build time.

## CP2 evaluation results

The following are the original CP2 evaluation results, not new benchmarks from the redesigned interface. Measured on a Samsung Galaxy Note20 5G (Exynos 990, Android 13) with the release build. Each result says
how it was obtained. The full evidence, raw logs and reproduction steps are in [`evaluation/`](evaluation/README.md).

| What | Result | Evidence |
|---|---|---|
| Automated tests | **158 / 158 passing** | automated software test |
| Priority rule picks the right obstacle | **22 / 22** scenarios (additive baseline: 19 / 22) | simulated input |
| Distance band correct with ±10 % box error | **90.9–92.7 %** | simulated input |
| Frame-to-decision latency (YOLOE) | **≈ 0.31 s** median (target ≤ 1 s) | on phone |
| Processed frames per second | **2.8** YOLOE · **2.9** COCO (target 5) | on phone |
| Battery, 20 min continuous guidance | **100 % → 83 %** | on phone |

> [!NOTE]
> Detection runs at about 3 FPS, and the phone reaches a severe thermal state within about 4 minutes of
> continuous use. Both are open issues on the roadmap below.

The later demo redesign was reported to pass **167/167 automated tests** and **6/6 CP2 evaluation tests** in the local checkout. The source must be committed and pushed before those results can be reproduced from GitHub. The new screenshots demonstrate visible detection and warning states; they are not proof of measured distance, audible playback, performance or usability.

## Getting started

**You need** the Flutter SDK 3.44 or later, the Android SDK, and an Android phone (7.0+, arm64) with USB debugging on.

```bash
git clone https://github.com/fnizar/ListenVision.git
cd ListenVision
flutter pub get

# Run on a connected phone with the YOLOE detector
flutter run --release --dart-define=DETECTOR=yoloe

# Or build installable APKs
flutter build apk --release --split-per-abi --target-platform android-arm64 --dart-define=DETECTOR=yoloe
flutter build apk --release --split-per-abi --target-platform android-arm64   # COCO baseline
```

Run the checks:

```bash
flutter analyze
flutter test
flutter test evaluation/dart/cp2_evaluation_test.dart   # distance and priority evaluation
```

## Using the app

1. Open ListenVision. The first launch plays a short spoken tutorial.
2. Hold the phone upright with the rear camera facing the way you walk.
3. Tap **Start Guidance**, or tap **Activate voice commands** and say *"Start guidance"*.
4. Listen for warnings such as *"Person ahead, nearby"*. Say or tap **Stop Guidance** when you're done.

**Settings** covers speech rate, voice, haptic warnings, larger text and voice commands.
**Developer mode** is enabled through Settings → Show camera diagnostics and resets when the app restarts. The original CP2 diagnostics and the redesigned demo interface are distinguished above.
The [app guide](docs/app-guide.md) covers every setting, voice command and guidance rule in detail.

## Project structure

```
lib/
├── controllers/   guidance flow (start, stop, speech hand-off)
├── models/        detector contract, obstacle categories, distance calibration
├── screens/       home, live guidance, settings, help, tutorial
├── services/      frame processing, detector isolate, distance, priority, audio, voice
├── theme/         colours and type
├── utils/         proximity and position helpers
└── widgets/       shared UI and the developer readout
assets/models/     YOLOE-11s (320) and YOLOv8n TFLite models
test/              unit and widget tests
evaluation/        evaluation scripts, raw device logs, results and figures
tool/              on-device detector benchmark
```

## Roadmap

- [ ] Faster detection (≥ 5 FPS) and less heat, for example a quantised model or fewer frames
- [ ] Field trials with tape-measured distances and real stairs, doors, poles, bins and walls
- [ ] Studies with blind and low-vision users
- [ ] More languages for speech and voice commands

## Author

**Fathima Nuha Nizar**, BSc (Hons) Computer Science, Sunway University. Built as a final-year capstone project.

## Acknowledgements

- [Ultralytics](https://github.com/ultralytics/ultralytics) for YOLOv8 and YOLOE
- [TensorFlow Lite](https://www.tensorflow.org/lite) and the [`tflite_flutter`](https://pub.dev/packages/tflite_flutter) package
- The [`camera`](https://pub.dev/packages/camera) and [`flutter_tts`](https://pub.dev/packages/flutter_tts) Flutter packages
- PASCAL VOC 2007 and COCO for offline evaluation data
