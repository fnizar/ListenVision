# ListenVision CP2 evaluation: status page

Status on 30 Nov 2026 (+08:00). Every number below comes from a saved raw file in this folder.
Code: commit `0830e915be5f8f532f8fa71d4dd348de4affd5ef` (26 Nov 2026 15:15, "Refine large-text diagnostics and voice status"),
recorded during the runs under its original ID `877153c` (see "Commit IDs" in `results/provenance.txt`).
The code is byte-identical under both IDs. Full provenance: `results/provenance.txt`.

## Evidence types

| Type | Meaning |
|---|---|
| Automated software test | `flutter test` on the project's own test suite |
| Simulated-input evaluation | production Dart classes fed generated inputs with known true values (`dart/`) |
| Offline image evaluation | TFLite models run on public labelled photos on a desktop CPU (`detection/`) |
| Physical-device measurement | the app on a Samsung Galaxy Note20 5G (SM-N981B, Exynos 990, Android 13), read over ADB (`device/`) |
| Manual verification | a person checks something by eye or ear (none done yet; see the checklist) |

Simulated and offline results are never phone measurements.

## Hashes used by every result

| Item | SHA256 |
|---|---|
| Commit | `0830e915be5f8f532f8fa71d4dd348de4affd5ef` (recorded as `877153c`) |
| YOLOE APK (`--dart-define=DETECTOR=yoloe`) | `c0976c4f1d49870e8ec2446d31d48bd4eae9bbffe2862d3ee8846283db352168` |
| COCO APK (no define) | `3777cd3a25d5fe382e8120e38c639881cfd4009bbf8e3a8b2fd7d10325f76841` |
| YOLOE model `listenvision_yoloe_320.tflite` (40,536,502 B) | `2b39cc22ac1591ab19a23576171eb62ffa9ad5dbdaa22dcfe4b63a4a98b557eb` |
| COCO model `yolo_model.tflite` (12,865,854 B) | `2c25a546beb09c090bbc00aa80759e7ce927093a6943d821d0b1f0a44b25fa4c` |

Both APKs were built here from the clean commit with
`flutter build apk --release --split-per-abi --target-platform android-arm64` (versionCode 2001, arm64-v8a, signer
"CN=ListenVision Test", the same signer as the reviewed APKs). Both contain the two model files above, byte-identical
to `assets/models/` and to the reviewed APKs in `ListenVision-Review/8c98cd0/apks` (which were built from the parent
commit `8c98cd0` and are not used here). Installed-APK hashes were checked on the phone after every install
(`builds/877153c/install_*.txt`).

## Results

| # | Result | Evidence type | Key figures | Source files | Commit / APK / model |
|---|---|---|---|---|---|
| 1 | Test suite | Automated software test | 158 passed, 0 failed, 0 skipped; analyzer 7 info items, all in `lib/` (same 7 as the reviewed build) | `results/automated/flutter_test_report.json`, `flutter_test_expanded.txt`, `flutter_analyze.txt`; `T1` | 877153c |
| 2 | Distance D1–D5 | Simulated-input evaluation | D3 band correct 100% at 0% box error, 92.7/90.9% at −10/+10%, 85.5/83.6% at −20/+20%; D4 68% of 125 cases; D5 all 7 frame-cut rows flagged as upper bounds | `results/simulated/D*.csv`; `F4`, `F5`, `T2` | 877153c |
| 3 | Prioritisation P1–P2 | Simulated-input evaluation | P1 tiered 22/22, additive baseline 19/22 (misses S04, S09, S19); P2 500 noisy trials per scenario (S12 empty frame skipped) | `results/simulated/P*.csv`; `F6`, `T3`, `T4` | 877153c |
| 4 | Detection, COCO model (VOC 2007 test, coco128) | Offline image evaluation | see files (not re-run) | `results/detection/coco_*`; `F1`–`F3` | model `2c25a546…` = model in the APK |
| 5 | Detection, YOLOE model | Offline image evaluation | VOC 2007 test: precision 0.37–0.83, recall 0.61–0.83 over five categories | `results/detection/yoloe_*`, figures F1–F3 | model `2b39cc22…` (float32, same file as in the 877153c APKs); rerun 30 Nov 2026. Earlier int8-model results archived in `_superseded_2026-11-30_yoloe-int8-model/` |
| 6 | Device and accelerator | Physical-device measurement | NNAPI HAL `eden-drv` 1.0–1.3 present; Vulkan compute | `device/runs/20261130-132050-info/` | YOLOE APK `c0976c4f…` |
| 7 | YOLOE session, Developer mode on (5 min, USB) | Physical-device measurement; FPS/latency transcribed from 9 screenshots | processed FPS median 2.8 (2.6–3.3); inference 300 ms (254–340); total latency 310 ms (266–354); dropped frames 90% (88–90); app CPU mean 283% of one core; AP 34.6→52.1 °C (max 52.5); thermal status reached 2 at 13:41:31 | `device/runs/20261130-133849-session/` (`developer_panel_transcribed.csv`, `readout_crops/`, `summary.json`); `F7`, `F9`, `F10`, `T5`, `T7`, `T8`, `T9` | YOLOE APK `c0976c4f…` |
| 8 | YOLOE session, Developer mode off (5 min, USB) | Physical-device measurement | app CPU mean 285%; AP 28.4→52.8 °C; thermal status reached 2 at 13:35:39; no FPS/latency (panel off) | `device/runs/20261130-133031-session/`; `T9` | YOLOE APK `c0976c4f…` |
| 9 | COCO session, Developer mode on (5 min, USB) | Physical-device measurement; transcribed from 8 screenshots | processed FPS median 2.9 (2.6–3.0); inference 262 ms (249–384); total latency 296.5 ms (275–416); dropped frames 91% (90–91); app CPU mean 266%; AP 38.8→50.2 °C (max 51.8); thermal status reached 1 at 14:23:59 | `device/runs/20261130-142027-session/`; `F7`, `F9`, `F10`, `T5`, `T7`, `T8`, `T9` | COCO APK `3777cd3a…` |
| 10 | Camera block (camera privacy, 17.2 s) | Physical-device measurement | low-light warning shown on screen; one TTS request 1.7 s after the block; "Guidance interrupted" not shown (camera privacy sends black frames, so this tests low light, not a true stall); warnings resumed 1.6 s after unblock | `device/runs/20261130-134650-stall/stall_analysis.txt` | YOLOE APK `c0976c4f…` |
| 11 | Battery, 20 min unplugged (Wi-Fi ADB, Developer mode off) | Physical-device measurement | 100%→83% (17 points) in 19.92 min; charge counter 3920→3296 mAh (624 mAh); current_now mean −1457 mA (median −1440); app CPU mean 278%; thermal status 0→1 (13:54:52)→2 (13:55:43)→3 (13:57:52), never 4; AP 38.1→52.7 °C (max 53.1) | `device/runs/20261130-135353-battery/` (`battery_summary.json`, `battery_charge_counter.txt`, `thermal_status_changes.csv`); `F7`, `F8`, `T6`, `T8` | YOLOE APK `c0976c4f…` |

Conditions: the Developer-mode sessions (rows 7 and 9) started with AP, battery and skin all below 35 °C (logged in
each run's `cooldown_before_start.txt` or `pre_session_state.txt`); the phone faced the same room (chairs and table)
on USB power. The battery run started below 35 °C on all three sensors (`pre_battery_log.txt`).

## Limitations
- FPS and latency are read by eye from screenshots of the in-app readout (UI dumps fail while it updates); each crop is saved next to the values.
- NNAPI was requested and the delegate was created, but how much of each model ran on the NPU is not observable.
- Session battery figures are not used (USB charging); only the unplugged run gives battery figures.
- Utterance text is not logged by release builds; speech timing comes from TTS service requests only, and audibility was not checked (media volume 1–3 of 15).
- One phone, one room, one sitting; no repeated trials.
- Offline YOLOE detection was rerun on `2b39cc22…` on 30 Nov 2026; the visual spot-check of unlabelled categories is in `results/detection/yoloe_voc_unlabelled_spotcheck_notes.md` (manual, approximate).

## Folder layout
- `dart/`: simulated distance and priority evaluation; `priority_scenarios.json` (expected answers written before any run).
- `detection/`: offline detection scripts. The PASCAL VOC 2007 test images are not included (Flickr terms); where to download them and how to rerun the evaluation are in `detection/DATASET.md`.
- `device/`: `run_device_eval.ps1` (phases info, session, stall, battery), `parse_session.py`, `battery_summary.py`; raw runs in `device/runs/<date-time>-<phase>/`.
- `builds/877153c/`: the two APKs used on the phone, build logs, signer and model checks; `universal_apk_not_used/` holds builds that were not installed.
- `results/`: `provenance.txt`, `automated/`, `simulated/`, `detection/`, `figures/` (F1–F10), `tables/` (T1–T9), `make_figures.py`.
- `_superseded_2026-11-30_old-checkout/`, `_superseded_2026-11-30_7c576fe/`: results from the wrong code or build, kept for the record. Do not cite.

## Reproduce
From `Documents/listenvision-final` in PowerShell:
1. `flutter test --reporter json > evaluation/results/automated/flutter_test_report.json`
2. `flutter test evaluation/dart/cp2_evaluation_test.dart`
3. Build both APKs with the command above; `adb install -r` the YOLOE APK.
4. `powershell -ExecutionPolicy Bypass -File evaluation\device\run_device_eval.ps1 -Phase info`
5. Turn on Settings → Developer mode (it resets when the app restarts), then `... -Phase session -Minutes 5 -ShotEvery 2`; stop guidance by hand afterwards; `python evaluation/device/parse_session.py <run>`
6. Restart the app, then `... -Phase stall`
7. Wi-Fi ADB on a network that allows device-to-device traffic, unplug, `... -Phase battery -Minutes 20 -Serial <ip>:5555`; `parse_session.py` and `battery_summary.py` on the run
8. `python evaluation/results/make_figures.py`
