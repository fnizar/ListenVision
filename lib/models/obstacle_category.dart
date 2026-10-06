/// Supported COCO labels only. Proposal categories require separate validation.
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

  static String? fromCoco(String rawClass) => cocoMapping[rawClass];
}
