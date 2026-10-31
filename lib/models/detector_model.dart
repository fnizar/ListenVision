import 'coco_labels.dart';

/// Prompts baked into the open-vocabulary export, in output-channel order.
/// Several prompts map to one guidance category (see [ObstacleCategory]).
const List<String> listenVisionPrompts = [
  'person',
  'chair',
  'table',
  'car',
  'bus',
  'truck',
  'motorcycle',
  'bicycle',
  'stairs',
  'door',
  'glass door',
  'pole',
  'trash bin',
  'wall',
];

/// One deployable TFLite detector and the contract its output must satisfy.
///
/// Both supported exports use the Ultralytics layout: input [1, 640, 640, 3]
/// float32 RGB in [0, 1]; output [1, 4 + classes, anchors] float32 with
/// centre/size coordinates normalised to the model input.
class DetectorModel {
  final String id;
  final String asset;
  final List<String> labels;

  /// Minimum class score kept before NMS. Open-vocabulary scores are lower
  /// than closed-set COCO scores, so each model carries its own threshold.
  final double confidenceThreshold;
  final int inputSize;

  /// Prediction count: 8400 at 640 input, 2100 at 320.
  final int anchors;

  /// True for exports whose input is [1, 3, H, W] (planar RGB) instead of
  /// [1, H, W, 3] (interleaved RGB).
  final bool channelsFirst;

  /// Channels after the class scores that box decoding ignores (for example
  /// 32 mask coefficients in a segmentation export).
  final int extraChannels;

  const DetectorModel({
    required this.id,
    required this.asset,
    required this.labels,
    required this.confidenceThreshold,
    this.inputSize = 640,
    this.anchors = 8400,
    this.channelsFirst = false,
    this.extraChannels = 0,
  });

  int get classCount => labels.length;
  int get outputChannels => 4 + labels.length + extraChannels;
  int get outputLength => outputChannels * anchors;
  int get inputLength => inputSize * inputSize * 3;
  List<int> get inputShape => channelsFirst
      ? [1, 3, inputSize, inputSize]
      : [1, inputSize, inputSize, 3];
  List<int> get outputShape => [1, outputChannels, anchors];

  /// Original 80-class COCO YOLOv8n export: covers 5 of the 10 categories.
  static const coco = DetectorModel(
    id: 'yolov8n-coco',
    asset: 'assets/models/yolo_model.tflite',
    labels: cocoLabels,
    confidenceThreshold: 0.60,
  );

  /// YOLOE-11s exported with [listenVisionPrompts] baked in: covers all ten
  /// proposal categories. Planar input; output 0 carries 4 box + 14 class +
  /// 32 mask-coefficient channels (masks unused). 320 input keeps phone
  /// latency close to the COCO model. Threshold from desktop parity checks;
  /// re-validate on the Samsung recordings.
  static const openVocabulary = DetectorModel(
    id: 'yoloe-11s-listenvision-320',
    // Float32 weights (39 MB): the int8-weight export uses hybrid kernels
    // that the phone's TFLite runtime may not load.
    asset: 'assets/models/listenvision_yoloe_320.tflite',
    labels: listenVisionPrompts,
    confidenceThreshold: 0.30,
    inputSize: 320,
    anchors: 2100,
    channelsFirst: true,
    extraChannels: 32,
  );

  /// The detector the app loads, chosen at build time so both can be compared
  /// on the phone: `flutter build apk --dart-define=DETECTOR=yoloe` selects
  /// [openVocabulary]; no define keeps [coco]. Tests always use [coco].
  static const _choice = String.fromEnvironment('DETECTOR');
  static const active = _choice == 'yoloe' ? openVocabulary : coco;
}
