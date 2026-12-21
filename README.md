<div align="center">

<img src="docs/images/banner.png" alt="ListenVision: one clear spoken warning from the phone in your pocket" width="100%">

<br>

![Flutter](https://img.shields.io/badge/Flutter-3.44-02569B?logo=flutter&logoColor=white)
![Android](https://img.shields.io/badge/Android-7.0%2B-3DDC84?logo=android&logoColor=white)
![TensorFlow Lite](https://img.shields.io/badge/TensorFlow%20Lite-on--device-FF6F00?logo=tensorflow&logoColor=white)
![Tests](https://img.shields.io/badge/tests-158%20passing-2ea44f)

**An Android app that watches the path ahead and tells a blind or low-vision walker<br>about the one obstacle that matters most, in a few words.**

*"Chair ahead, very close."*

</div>

<!-- DEMO VIDEO: replace this comment with the demo GIF and video link once recorded -->

> [!IMPORTANT]
> ListenVision **supplements** a white cane, guide dog or other mobility aid. It never replaces one.
> The camera can miss obstacles, so silence never means the way is clear.

<br>

## ✨ What it does

| | |
|---|---|
| 🎯 **One warning, not a list** | Picks the single most important obstacle instead of reading out everything it sees. |
| 📏 **Knows roughly how far** | Every warning carries a distance band: *very close*, *nearby* or *far*. |
| 🚶 **Watches your path** | Obstacles off to the side of your walking path stay quiet. |
| 🗂️ **Ten obstacle types** | Stairs, vehicles, doors, people, poles, bicycles, walls, chairs, tables and bins. |
| 🎙️ **Hands-free** | Say *"Start guidance"*, *"Stop guidance"*, *"Open settings"* or *"Repeat"*. |
| 🛡️ **Says when it can't see** | Speaks up when it's too dark or the camera stops responding. |
| 📴 **Runs on the phone** | Detection and decisions happen on the device. No extra hardware, no cloud. |

<br>

## 📱 The app

<div align="center">

| Start | Guidance | Settings |
| :---: | :---: | :---: |
| <img src="docs/images/spark-home.webp" width="210" alt="Home screen with Start Guidance"> | <img src="docs/images/spark-user-table.webp" width="210" alt="Guidance selecting a table"> | <img src="docs/images/spark-settings.webp" width="210" alt="Speech and voice settings"> |
| Big buttons, a spoken welcome and a short voice-led tutorial | The chosen obstacle is outlined in yellow and spoken aloud | Speech rate, voice, vibration and larger text |

</div>

<br>

## ⚙️ How it works

```mermaid
flowchart LR
    A[📷 Camera] --> B[Detect objects]
    B --> C[Estimate distance<br>and position]
    C --> D{Pick the most<br>important one}
    D --> E[🔊 Speak it once]
```

The app compares obstacles in a fixed order: **closest first**, then **most dangerous**, then **biggest**, then **most certain**.
The same warning never repeats within 3 seconds, and a new obstacle waits 2 seconds unless it is more urgent.

<br>

## 📊 Results at a glance

<div align="center">

| 🎯 Right obstacle chosen | ⚡ Decision time | 🧪 Automated tests |
| :---: | :---: | :---: |
| **22 / 22** scenarios | **≈ 0.3 s** | **158 / 158** |
| simple points rule: 19 / 22 | from camera frame to decision | passing |

</div>

Honest limits: detection runs at about **3 frames per second** (target 5), and the phone gets hot within about 4 minutes of continuous use.
Distance and priority were tested with simulated inputs, and no study with blind users has been done yet.
Full evidence, raw logs and how to reproduce every number are in [`evaluation/`](evaluation/README.md).

<br>

## 🚀 Try it

You need Flutter 3.44+, the Android SDK and an Android phone (7.0+) with USB debugging on.

```bash
git clone https://github.com/fnizar/ListenVision.git
cd ListenVision
flutter pub get
flutter run --release --dart-define=DETECTOR=yoloe
```

<details>
<summary><b>More detail: detectors, build commands and tests</b></summary>

<br>

**Two detectors.** YOLOE-11s covers all ten obstacle types (`--dart-define=DETECTOR=yoloe`).
YOLOv8n covers five COCO types and is the default when the flag is left out.

**Build installable APKs**

```bash
flutter build apk --release --split-per-abi --target-platform android-arm64 --dart-define=DETECTOR=yoloe
flutter build apk --release --split-per-abi --target-platform android-arm64   # COCO baseline
```

**Run the checks**

```bash
flutter analyze
flutter test
flutter test evaluation/dart/cp2_evaluation_test.dart   # distance and priority evaluation
```

**Priority rule in full**

| Order | Criterion | Example |
|---|---|---|
| 1 | Distance band | a very close chair beats a nearby car |
| 2 | Danger level | stairs and vehicles beat people and doors, which beat chairs and walls |
| 3 | Size on screen | the bigger object in view |
| 4 | Confidence | the surer detection |

**Note on versions.** The measured results come from the CP2 build in this repository (commit `0830e91`).
The screenshots show a later interface redesign; its source has not been published yet, and it was not re-measured.

</details>

<details>
<summary><b>Project structure</b></summary>

```
lib/
├── controllers/   guidance flow (start, stop, speech hand-off)
├── models/        detector contract, obstacle categories, distance calibration
├── screens/       home, live guidance, settings, help, tutorial
├── services/      frame processing, detector, distance, priority, audio, voice
├── theme/         colours and type
├── utils/         proximity and position helpers
└── widgets/       shared UI and the developer readout
assets/models/     YOLOE-11s and YOLOv8n TensorFlow Lite models
test/              unit and widget tests
evaluation/        evaluation scripts, raw device logs, results and figures
```

</details>

<br>

## 🗺️ What's next

- [ ] Faster detection (5+ frames per second) and less heat
- [ ] Real-world trials with measured distances and real stairs, doors and poles
- [ ] Testing with blind and low-vision users
- [ ] More languages

<br>

<div align="center">

Made by **Fathima Nuha Nizar** · BSc (Hons) Computer Science · Sunway University

<sub>Built with <a href="https://github.com/ultralytics/ultralytics">Ultralytics YOLO</a>, <a href="https://www.tensorflow.org/lite">TensorFlow Lite</a> and <a href="https://flutter.dev">Flutter</a>. Evaluated with PASCAL VOC 2007.</sub>

</div>
