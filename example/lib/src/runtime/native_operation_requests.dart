import 'package:aqli_edge/aqli_edge.dart';
import 'package:path/path.dart' as p;

import '../models/example_models.dart';
import '../models/model_uri.dart';
import '../services/stt_audio_files.dart';
import '../services/vision_image_files.dart';

const int minimumGeneratedTokens = 1;
const int maximumGeneratedTokens = 32;

class RunRequestSnapshot {
  const RunRequestSnapshot({
    required this.runMode,
    required this.selectedFormat,
    required this.ttsOutputMode,
    required this.voice,
    required this.maxGeneratedTokens,
  });

  final RunMode runMode;
  final AqliEdgeModelFormat selectedFormat;
  final TtsOutputMode ttsOutputMode;
  final String voice;
  final int maxGeneratedTokens;

  bool get isTts => runMode == RunMode.tts;

  bool get isStt => runMode == RunMode.stt;

  bool get isVision => runMode == RunMode.vision;

  String? get formatWarning =>
      ttsFormatWarning(runMode: runMode, selectedFormat: selectedFormat);

  String requestLogLine(String modelPath) {
    return runRequestLogLine(
      runMode: runMode,
      selectedFormat: selectedFormat,
      modelPath: modelPath,
    );
  }

  String bridgeInvocationLog() {
    return nativeBridgeInvocationLog(
      runMode: runMode,
      maxGeneratedTokens: maxGeneratedTokens,
    );
  }

  AqliEdgeOperationRequest edgeOperationRequest({
    required String prompt,
    required String modelPath,
    String? inputPath,
    String? outputPath,
  }) {
    return edgeOperationRequestForRunMode(
      runMode: runMode,
      prompt: prompt,
      modelPath: modelPath,
      inputPath: inputPath,
      selectedFormat: selectedFormat,
      voice: voice,
      outputPath: outputPath,
      maxGeneratedTokens: maxGeneratedTokens,
    );
  }

  AqliEdgeTextRequest edgeTextRequest({
    required String prompt,
    required String modelPath,
    String? inputPath,
    String? outputPath,
  }) {
    return edgeTextRequestForRunMode(
      runMode: runMode,
      prompt: prompt,
      modelPath: modelPath,
      inputPath: inputPath,
      selectedFormat: selectedFormat,
      voice: voice,
      outputPath: outputPath,
      maxGeneratedTokens: maxGeneratedTokens,
    );
  }
}

class NativeOperationRequestPlan {
  const NativeOperationRequestPlan({
    required this.snapshot,
    required this.prompt,
    required this.modelPath,
    this.inputPath,
    this.outputPath,
  });

  final RunRequestSnapshot snapshot;
  final String prompt;
  final String modelPath;
  final String? inputPath;
  final String? outputPath;

  AqliEdgeOperationRequest get request {
    return snapshot.edgeOperationRequest(
      prompt: prompt,
      modelPath: modelPath,
      inputPath: inputPath,
      outputPath: outputPath,
    );
  }

  String get requestLogLine => snapshot.requestLogLine(modelPath);

  String get bridgeInvocationLog => snapshot.bridgeInvocationLog();

  NativeOperationRequestPlan withInputPath(String? value) {
    return NativeOperationRequestPlan(
      snapshot: snapshot,
      prompt: prompt,
      modelPath: modelPath,
      inputPath: value,
      outputPath: outputPath,
    );
  }
}

String? ttsFormatWarning({
  required RunMode runMode,
  required AqliEdgeModelFormat selectedFormat,
}) {
  if (runMode != RunMode.tts || selectedFormat == AqliEdgeModelFormat.onnx) {
    return null;
  }
  return 'TTS usually needs a TTS-capable model; selected format is '
      '${selectedFormat.value}';
}

bool shouldLogNativeRuntimeSelection(String modelPath) {
  return isFileBackedModelPath(modelPath);
}

String nativeModeForRunMode(RunMode runMode) {
  return switch (runMode) {
    RunMode.text => 'text',
    RunMode.tts => 'tts',
    RunMode.stt => 'stt',
    RunMode.vision => 'vision',
  };
}

String runPromptForRunMode({
  required RunMode runMode,
  required String prompt,
  String sttAudioPath = '',
  String visionImagePath = '',
}) {
  if (runMode == RunMode.stt) {
    return expandedSttAudioPath(sttAudioPath);
  }
  return prompt.trim();
}

String userChatTextForRunMode({
  required RunMode runMode,
  required String prompt,
  String sttAudioPath = '',
  String visionImagePath = '',
}) {
  final requestPrompt = runPromptForRunMode(
    runMode: runMode,
    prompt: prompt,
    sttAudioPath: sttAudioPath,
    visionImagePath: visionImagePath,
  );
  if (runMode == RunMode.stt && requestPrompt.isNotEmpty) {
    return 'Transcribe audio: ${p.basename(requestPrompt)}';
  }
  if (runMode == RunMode.vision) {
    return visionUserChatText(prompt: prompt, imagePath: visionImagePath);
  }
  return requestPrompt;
}

String? runInputPathForRunMode({
  required RunMode runMode,
  required String sttAudioPath,
  required String visionImagePath,
}) {
  final inputPath = switch (runMode) {
    RunMode.stt => expandedSttAudioPath(sttAudioPath),
    RunMode.vision => expandedVisionImagePath(visionImagePath),
    _ => '',
  };
  return inputPath.trim().isEmpty ? null : inputPath;
}

int clampGeneratedTokens(int value) {
  return value.clamp(minimumGeneratedTokens, maximumGeneratedTokens).toInt();
}

String maxGeneratedTokensLogLine(int value) {
  return 'Max generated tokens set to ${clampGeneratedTokens(value)}';
}

String runRequestLogLine({
  required RunMode runMode,
  required AqliEdgeModelFormat selectedFormat,
  required String modelPath,
}) {
  return 'Running ${runMode.label.toLowerCase()} request '
      'format=${selectedFormat.value} model=$modelPath';
}

AqliEdgeOperationRequest edgeOperationRequestForRunMode({
  required RunMode runMode,
  required AqliEdgeModelFormat selectedFormat,
  required String prompt,
  required String modelPath,
  required String voice,
  required int maxGeneratedTokens,
  String? inputPath,
  String? outputPath,
}) {
  return AqliEdgeOperationRequest(
    prompt: prompt,
    modelPath: modelPath,
    format: selectedFormat,
    mode: nativeModeForRunMode(runMode),
    inputPath: inputPath,
    voice: runMode == RunMode.tts ? voice.trim() : null,
    outputPath: outputPath,
    maxGeneratedTokens: runMode == RunMode.text || runMode == RunMode.vision
        ? clampGeneratedTokens(maxGeneratedTokens)
        : null,
  );
}

AqliEdgeTextRequest edgeTextRequestForRunMode({
  required RunMode runMode,
  required AqliEdgeModelFormat selectedFormat,
  required String prompt,
  required String modelPath,
  required String voice,
  required int maxGeneratedTokens,
  String? inputPath,
  String? outputPath,
}) {
  return AqliEdgeTextRequest(
    prompt: prompt,
    modelPath: modelPath,
    format: selectedFormat,
    mode: nativeModeForRunMode(runMode),
    inputPath: inputPath,
    voice: runMode == RunMode.tts ? voice.trim() : null,
    outputPath: outputPath,
    maxGeneratedTokens: runMode == RunMode.text || runMode == RunMode.vision
        ? clampGeneratedTokens(maxGeneratedTokens)
        : null,
  );
}

String nativeBridgeInvocationLog({
  required RunMode runMode,
  required int maxGeneratedTokens,
}) {
  final maxTokens = runMode == RunMode.text || runMode == RunMode.vision
      ? clampGeneratedTokens(maxGeneratedTokens)
      : 0;
  return 'Using Aqli Edge native bridge through Flutter plugin '
      '(maxTokens=$maxTokens)';
}
