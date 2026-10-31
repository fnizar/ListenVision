import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:listenvision/models/detector_model.dart';
import 'package:listenvision/models/obstacle_category.dart';
import 'package:listenvision/services/yolo_frame_processor.dart';

void main() {
  test('every open-vocabulary prompt maps to a guidance category', () {
    final categories = {
      for (final label in listenVisionPrompts) ObstacleCategory.fromLabel(label),
    };
    expect(categories.contains(null), isFalse);
    expect(categories, {
      'person',
      'chair',
      'table',
      'vehicle',
      'bicycle',
      'stairs',
      'door',
      'pole',
      'trash bin',
      'wall',
    });
    for (final category in categories) {
      expect(ObstacleCategory.severity[category], isNotNull);
    }
  });

  test('model contracts derive tensor shapes from labels', () {
    expect(DetectorModel.coco.outputShape, [1, 84, 8400]);
    expect(DetectorModel.openVocabulary.outputShape, [1, 18, 8400]);
    expect(DetectorModel.coco.inputShape, [1, 640, 640, 3]);
  });

  test('decoder reads stairs from an open-vocabulary output', () {
    const model = DetectorModel.openVocabulary;
    final output = Float32List(model.outputLength);
    const anchor = 7;
    final stairs = listenVisionPrompts.indexOf('stairs');
    void put(int channel, double value) =>
        output[channel * model.anchors + anchor] = value;
    put(0, 0.5);
    put(1, 0.5);
    put(2, 0.25);
    put(3, 0.25);
    put(4 + stairs, 0.45);
    const geometry = YoloFrameGeometry(640, 640, 640, 640, 0, 0);
    final boxes = decodeYoloOutput(output, geometry, model: model);
    expect(boxes, hasLength(1));
    expect(boxes.single['classId'], stairs);
    // Below this model's threshold: dropped.
    put(4 + stairs, model.confidenceThreshold - 0.01);
    expect(decodeYoloOutput(output, geometry, model: model), isEmpty);
    expect(
      () => decodeYoloOutput(Float32List(10), geometry, model: model),
      throwsStateError,
    );
  });
}
