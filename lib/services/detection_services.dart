import '../models/detection.dart';
import '../models/coco_labels.dart';

class DetectionService {
  List<Detection> decodeOutput(
    List<List<List<double>>> output, {
    double confidenceThreshold = 0.5,
  }) {
    final List<Detection> detections = [];

    if (output.isEmpty) {
      return detections;
    }

    final prediction = output[0];

    if (prediction.length < 5) {
      return detections;
    }

    final int numberOfPredictions = prediction[0].length;

    for (int i = 0; i < numberOfPredictions; i++) {
      final double x = prediction[0][i];
      final double y = prediction[1][i];
      final double width = prediction[2][i];
      final double height = prediction[3][i];

      double bestConfidence = 0.0;
      int bestClassIndex = -1;

      for (int classIndex = 4;
          classIndex < prediction.length;
          classIndex++) {
        final double confidence = prediction[classIndex][i];

        if (confidence > bestConfidence) {
          bestConfidence = confidence;
          bestClassIndex = classIndex - 4;
        }
      }

      if (bestConfidence < confidenceThreshold) {
        continue;
      }

      if (bestClassIndex < 0 ||
          bestClassIndex >= cocoLabels.length) {
        continue;
      }

      detections.add(
        Detection(
          className: cocoLabels[bestClassIndex],
          x: x,
          y: y,
          width: width,
          height: height,
          confidence: bestConfidence,
        ),
      );
    }

    return detections;
  }
}