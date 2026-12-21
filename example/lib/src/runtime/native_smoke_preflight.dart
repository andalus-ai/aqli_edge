import '../models/example_models.dart';
import '../services/model_paths.dart';
import '../services/stt_audio_files.dart';
import '../services/vision_image_files.dart';
import 'run_readiness.dart';

class NativeSmokePreflightState {
  const NativeSmokePreflightState({
    required this.sttAudioPathState,
    required this.visionImagePathState,
    required this.blockReason,
  });

  final SttAudioPathState sttAudioPathState;
  final VisionImagePathState visionImagePathState;
  final String? blockReason;

  bool get canRun => blockReason == null;
}

NativeSmokePreflightState nativeSmokePreflightState({
  required RunMode runMode,
  required String typedModelPath,
  required String? selectedModelPath,
  required String sttAudioPath,
  required String? sttAudioImportRootPath,
  required String visionImagePath,
  required String? visionImageImportRootPath,
  required bool running,
  required bool downloading,
  required bool importingLocalModel,
  required bool pickingModel,
  required bool pickingModelDirectory,
  required bool pickingDownloadDirectory,
  required bool pickingTokenizer,
  required bool pickingSttAudio,
  required bool pickingVisionImage,
  required bool loadingRuntime,
  String? homeDirectory,
  bool Function(String path)? fileExists,
  bool Function(String path)? directoryExists,
  int? Function(String path)? fileLength,
}) {
  final sttAudio = sttAudioPathState(
    runMode: runMode,
    audioPath: sttAudioPath,
    homeDirectory: homeDirectory,
    sttAudioImportRootPath: sttAudioImportRootPath,
    fileExists: fileExists,
    directoryExists: directoryExists,
    fileLength: fileLength,
  );
  final visionImage = visionImagePathState(
    runMode: runMode,
    imagePath: visionImagePath,
    homeDirectory: homeDirectory,
    visionImageImportRootPath: visionImageImportRootPath,
    fileExists: fileExists,
    directoryExists: directoryExists,
    fileLength: fileLength,
  );
  final busyBlockReason = runPreflightBlockReason(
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
    pendingModelPathChange: hasPendingModelPathChange(
      typedPath: typedModelPath,
      selectedModelPath: selectedModelPath,
    ),
  );

  return NativeSmokePreflightState(
    sttAudioPathState: sttAudio,
    visionImagePathState: visionImage,
    blockReason:
        busyBlockReason ?? sttAudio.blockReason ?? visionImage.blockReason,
  );
}
