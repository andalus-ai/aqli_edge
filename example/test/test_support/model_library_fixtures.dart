import 'package:aqli_edge/aqli_edge.dart';
import 'package:aqli_edge_example/src/models/example_models.dart';
import 'package:aqli_edge_example/src/services/model_library.dart';

List<ModelLibraryEntry> testSavedModelEntries() {
  return [
    ModelLibraryEntry.selection(
      source: ModelSource.huggingFace,
      format: AqliEdgeModelFormat.litert,
      modelPath: '/tmp/saved.litertlm',
      label: 'saved.litertlm',
      updatedAt: DateTime.utc(2026, 5, 30, 10),
    ),
    ModelLibraryEntry.selection(
      source: ModelSource.local,
      format: AqliEdgeModelFormat.onnx,
      modelPath: '/tmp/saved-onnx.onnx',
      label: 'saved-onnx.onnx',
      updatedAt: DateTime.utc(2026, 5, 30, 9),
    ),
  ];
}
