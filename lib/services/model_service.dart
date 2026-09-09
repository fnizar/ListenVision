import 'package:tflite_flutter/tflite_flutter.dart';

class ModelService {
  Interpreter? interpreter;

  Future<void> loadModel() async {
    interpreter = await Interpreter.fromAsset(
      'assets/models/yolo_model.tflite',
    );
  }

  List<int>? getInputShape() {
    if (interpreter == null) {
      return null;
    }

    return interpreter!.getInputTensor(0).shape;
  }

  List<int>? getOutputShape() {
    if (interpreter == null) {
      return null;
    }

    return interpreter!.getOutputTensor(0).shape;
  }

  TensorType? getInputType() {
    if (interpreter == null) {
      return null;
    }

    return interpreter!.getInputTensor(0).type;
  }

  TensorType? getOutputType() {
    if (interpreter == null) {
      return null;
    }

    return interpreter!.getOutputTensor(0).type;
  }

  void printModelInfo() {
    if (interpreter == null) {
      print('Model has not been loaded.');
      return;
    }

    print('YOLO model information:');
    print('Input shape: ${getInputShape()}');
    print('Input type: ${getInputType()}');
    print('Output shape: ${getOutputShape()}');
    print('Output type: ${getOutputType()}');
  }

  void disposeModel() {
    interpreter?.close();
  }
}