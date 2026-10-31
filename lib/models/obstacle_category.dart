/// Maps raw detector labels (COCO names or open-vocabulary prompts) to the
/// ten ListenVision guidance categories. Unmapped labels are never guided.
class ObstacleCategory {
  static const cocoMapping = <String, String>{
    'person': 'person',
    'chair': 'chair',
    'dining table': 'table',
    'bicycle': 'bicycle',
    'car': 'vehicle',
    'bus': 'vehicle',
    'truck': 'vehicle',
    'motorcycle': 'vehicle',
  };

  /// Additional prompts used by the open-vocabulary detector.
  static const promptMapping = <String, String>{
    'table': 'table',
    'stairs': 'stairs',
    'door': 'door',
    'glass door': 'door',
    'pole': 'pole',
    'trash bin': 'trash bin',
    'wall': 'wall',
  };

  /// Risk tier from proposal Table 3.3 (3 = high, 2 = medium, 1 = low).
  static const severity = <String, int>{
    'stairs': 3,
    'vehicle': 3,
    'door': 2,
    'person': 2,
    'pole': 2,
    'bicycle': 2,
    'wall': 1,
    'chair': 1,
    'table': 1,
    'trash bin': 1,
  };

  static String? fromLabel(String rawClass) =>
      cocoMapping[rawClass] ?? promptMapping[rawClass];

  /// Kept for existing callers; accepts any supported detector label.
  static String? fromCoco(String rawClass) => fromLabel(rawClass);
}
