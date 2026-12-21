import 'package:aqli_edge/aqli_edge.dart';

import '../models/example_models.dart';
import '../services/model_paths.dart';
import '../services/stt_audio_files.dart';
import '../services/vision_image_files.dart';
import 'run_readiness.dart';

/// Bundles media input state with the final run readiness contract.
class ChatActionState {
  const ChatActionState({
    required this.sttAudioPathState,
    required this.visionImagePathState,
    required this.runReadiness,
  });

  final SttAudioPathState sttAudioPathState;
  final VisionImagePathState visionImagePathState;
  final RunReadinessState runReadiness;

  String? get blockReason => runReadiness.blockReason;
}

ChatActionState chatActionState({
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
  required AqliEdgeNativeOperationRequestContract? requestContract,
  required bool probingModel,
  required AqliEdgeModelProbe? probe,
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
  final preflightBlockReason =
      busyBlockReason ?? sttAudio.blockReason ?? visionImage.blockReason;
  final runReadiness = runReadinessStateFromContracts(
    preflightBlockReason: preflightBlockReason,
    requestContract: requestContract,
    probingModel: probingModel,
    probe: probe,
  );
  return ChatActionState(
    sttAudioPathState: sttAudio,
    visionImagePathState: visionImage,
    runReadiness: runReadiness,
  );
}
