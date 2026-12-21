import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/models/example_models.dart';
import 'package:aqli_edge_example/src/runtime/native_smoke_preflight.dart';

void main() {
  group('nativeSmokePreflightState', () {
    test('keeps busy state ahead of media validation', () {
      final state = _state(runMode: RunMode.stt, running: true);

      expect(state.sttAudioPathState.blockReason, 'Choose an audio file');
      expect(state.blockReason, 'Request is already running');
      expect(state.canRun, isFalse);
    });

    test('blocks pending typed model path changes', () {
      final state = _state(
        typedModelPath: '/tmp/next.litertlm',
        selectedModelPath: '/tmp/current.litertlm',
      );

      expect(state.blockReason, 'Apply model path changes before running');
      expect(state.canRun, isFalse);
    });

    test('validates required STT audio paths', () {
      final state = _state(runMode: RunMode.stt);

      expect(state.sttAudioPathState.status, 'No audio file selected');
      expect(state.blockReason, 'Choose an audio file');
      expect(state.canRun, isFalse);
    });

    test('validates required Vision image paths', () {
      final state = _state(
        runMode: RunMode.vision,
        visionImagePath: '/tmp/frame.png',
        fileExists: (_) => true,
        directoryExists: (_) => false,
        fileLength: (_) => 2048,
      );

      expect(state.visionImagePathState.ready, isTrue);
      expect(state.visionImagePathState.status, 'Ready: frame.png (2.0 KB)');
      expect(state.blockReason, isNull);
      expect(state.canRun, isTrue);
    });

    test('keeps text smoke media optional', () {
      final state = _state();

      expect(state.sttAudioPathState.status, 'Not required');
      expect(state.visionImagePathState.status, 'Not required');
      expect(state.blockReason, isNull);
      expect(state.canRun, isTrue);
    });
  });
}

NativeSmokePreflightState _state({
  RunMode runMode = RunMode.text,
  String typedModelPath = '',
  String? selectedModelPath,
  String sttAudioPath = '',
  String? sttAudioImportRootPath,
  String visionImagePath = '',
  String? visionImageImportRootPath,
  bool running = false,
  bool downloading = false,
  bool importingLocalModel = false,
  bool pickingModel = false,
  bool pickingModelDirectory = false,
  bool pickingDownloadDirectory = false,
  bool pickingTokenizer = false,
  bool pickingSttAudio = false,
  bool pickingVisionImage = false,
  bool loadingRuntime = false,
  bool Function(String path)? fileExists,
  bool Function(String path)? directoryExists,
  int? Function(String path)? fileLength,
}) {
  return nativeSmokePreflightState(
    runMode: runMode,
    typedModelPath: typedModelPath,
    selectedModelPath: selectedModelPath,
    sttAudioPath: sttAudioPath,
    sttAudioImportRootPath: sttAudioImportRootPath,
    visionImagePath: visionImagePath,
    visionImageImportRootPath: visionImageImportRootPath,
    running: running,
    downloading: downloading,
    importingLocalModel: importingLocalModel,
    pickingModel: pickingModel,
    pickingModelDirectory: pickingModelDirectory,
    pickingDownloadDirectory: pickingDownloadDirectory,
    pickingTokenizer: pickingTokenizer,
    pickingSttAudio: pickingSttAudio,
    pickingVisionImage: pickingVisionImage,
    loadingRuntime: loadingRuntime,
    fileExists: fileExists,
    directoryExists: directoryExists,
    fileLength: fileLength,
  );
}
