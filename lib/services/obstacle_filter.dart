import '../models/detection.dart';

class ObstacleFilter {
  // COCO classes that correspond to ListenVision obstacle categories.
  static const Set<String> relevantClasses = {
    // Pedestrian
    'person',

    // Chair
    'chair',

    // Table
    'dining table',

    // Vehicle
    'car',
    'motorcycle',
    'bus',
    'truck',

    // Bicycle
    'bicycle',
  };

  static List<Detection> filterRelevantObstacles(
    List<Detection> detections,
  ) {
    return detections.where((detection) {
      return relevantClasses.contains(detection.className);
    }).toList();
  }
}