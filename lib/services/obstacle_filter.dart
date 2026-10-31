import '../models/detection.dart';
import '../models/obstacle_category.dart';

class ObstacleFilter {
  static Set<String> get relevantClasses => {
    ...ObstacleCategory.cocoMapping.keys,
    ...ObstacleCategory.promptMapping.keys,
  };

  static List<Detection> filterRelevantObstacles(List<Detection> detections) =>
      detections
          .where(
            (detection) =>
                ObstacleCategory.fromCoco(detection.className) != null,
          )
          .toList();
}
