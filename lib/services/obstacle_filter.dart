import '../models/detection.dart';
import '../models/obstacle_category.dart';

class ObstacleFilter {
  static Set<String> get relevantClasses =>
      ObstacleCategory.cocoMapping.keys.toSet();

  static List<Detection> filterRelevantObstacles(List<Detection> detections) =>
      detections
          .where(
            (detection) =>
                ObstacleCategory.fromCoco(detection.className) != null,
          )
          .toList();
}
