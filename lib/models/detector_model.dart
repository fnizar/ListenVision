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
  final int anchors;

  const DetectorModel({
    required this.id,
    required this.asset,
    required this.labels,
    required this.confidenceThreshold,
    this.inputSize = 640,
    this.anchors = 8400,
  });

  int get classCount => labels.length;
  int get outputChannels => 4 + labels.length;
  int get outputLength => outputChannels * anchors;
  List<int> get inputShape => [1, inputSize, inputSize, 3];
  List<int> get outputShape => [1, outputChannels, anchors];

  /// Original 80-class COCO YOLOv8n export: covers 5 of the 10 categories.
  static const coco = DetectorModel(
    id: 'yolov8n-coco',
    asset: 'assets/models/yolo_model.tflite',
    labels: cocoLabels,
    confidenceThreshold: 0.60,
  );

  /// YOLO-World v2 (small) exported with [listenVisionPrompts]: covers all
  /// ten proposal categories. Threshold set from desktop parity checks and
  /// must be re-validated on the Samsung recordings.
  static const openVocabulary = DetectorModel(
    id: 'yolov8s-worldv2-listenvision',
    asset: 'assets/models/listenvision_world.tflite',
    labels: listenVisionPrompts,
    confidenceThreshold: 0.30,
  );

  /// The detector the app loads. Change here only after on-device validation.
  static const active = coco;
}
