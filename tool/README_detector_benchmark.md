# Phase 1B detector benchmark

Normal app entrypoint, YOLO weights, 640 input, 0.60 threshold, eight-label whitelist,
0.45 class-aware NMS, 30-box cap, scoring and speech rules are unchanged.

## What changed / what the timers mean

A persistent isolate borrows the camera-owned interpreter once. In tflite_flutter
0.12.1 `Interpreter.fromAddress` calls `allocateTensors()` in its constructor even
when `allocated:true` is passed. It is no longer called per frame. The worker owns
one float32 input; all padding is reset per frame. Input is copied as typed bytes;
output is a fresh read-only float32 tensor view consumed before the next invoke.
The worker must acknowledge closure before its parent deletes the interpreter.

`ListenVisionPerf record=completed_frame timing_schema=direct_tensor_v2` is emitted
at most once per completed frame in debug builds, independently of developer-panel
refresh, dropped callbacks and TTS. Null means unavailable. All durations are us.

- prepare_us: same YUV sampling/rotation/letterbox/RGB arithmetic.
- input_copy_us: input bytes copied into the existing tensor.
- invoke_us: synchronous native invoke only, INCLUDING delegate execution/waiting.
- output_view_us: acquiring the readable output view (not nested conversion).
- decode_nms_us: unchanged decoding/filtering/NMS.
- worker_total_us: worker processing; worker_roundtrip_us additionally includes
  snapshot transfer, dispatch and result transfer. Do not add these overlapping totals.
- guidance_us includes observation construction/selection; selection_us is a subset.
- total_us remains application frame receipt to processing completion, NOT sensor
  capture, speech request acceptance or audible speech onset.

Phase 1 inference_call_us included input marshalling and nested output conversion.
Do NOT compare that field directly with v2 invoke_us as though scopes were equal.
Global callbacks use ListenVisionTts and frame=unattributed. No old timing record is
re-emitted when audio status changes. No per-frame history or queued camera frames
is introduced.

## Controlled same-input Samsung procedure

1. Save/stop any running debug session. Keep the phone unlocked and foreground,
   with camera permission granted, fixed power/thermal conditions and other apps
   quiet. Record device/OS, model SHA256, build mode and battery temperature.
2. Run:

   flutter run --profile --no-pub -d RFCN80MA1ZX -t tool/benchmark_detector.dart --dart-define=BENCH_RUNS=30

   This temporary benchmark entrypoint captures ONE rear-camera YUV snapshot into
   memory, then closes the camera. It retains no image file and uses exactly those
   bytes for every path. The normal app's UI is not changed.
3. Capture logcat lines tagged ListenVisionBench and native tflite/NNAPI logs. Each
   requested mode (NNAPI true/false, two threads) tests the historical Phase 1
   compute/run path and the persistent direct-tensor path in the SAME profile APK.
   Three warmups and raw-output verification are excluded from measured samples.
   All 705600 outputs must match exactly within each requested mode; a mismatch,
   FAILED marker, missing DONE or backgrounding invalidates the run.
4. Repeat at least three times, cooling between runs. Reverse the order with
   --dart-define=BENCH_REVERSE=true. Report sample count, median, p95, range and
   thermal state. Compare roundtrip_us (common scopes), not differently scoped
   inference fields. Repeat using person/chair/vehicle and cluttered scenes.
5. Restore the normal entrypoint with flutter run --profile --no-pub -d RFCN80MA1ZX
   -t lib/main.dart. Separately collect live-frame processing/drop counters and
   validate detections/audio; frozen-input timings exclude observation/guidance,
   speech and camera acquisition and are not a full navigation benchmark.

## Delegate limitation

`useNnApiForAndroid` is a request, not proof of accelerated partitions. The installed
Dart C API has no execution-plan/delegated-node query. Compare NNAPI-requested and
NNAPI-disabled timings without naming a particular accelerator or claiming fallback
unless native runtime/profiler evidence proves it. SL diagnostic-callback warnings
alone do NOT prove CPU fallback. The normal app still requests NNAPI with two threads;
no backend is selected as faster based on an assumption or one preliminary run.
