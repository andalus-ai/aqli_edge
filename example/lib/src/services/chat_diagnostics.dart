import '../models/example_models.dart';
import '../runtime/native_run_diagnostics.dart';
import '../runtime/run_input_summary.dart';
import '../runtime/run_readiness.dart';
import 'stt_audio_files.dart';
import 'vision_image_files.dart';

const String chatDiagnosticsCopiedMessage = 'Redacted chat diagnostics copied';
const String chatDiagnosticsCopyFailedMessage =
    'Could not copy chat diagnostics';

String exportChatDiagnostics({
  required RunMode runMode,
  required TtsOutputMode ttsOutputMode,
  required int maxGeneratedTokens,
  required String prompt,
  required String voice,
  required SttAudioPathState sttAudioPathState,
  required VisionImagePathState visionImagePathState,
  required RunReadinessState runReadiness,
  required bool running,
  required bool pickingSttAudio,
  required bool pickingVisionImage,
  required int messageCount,
  NativeRunDiagnostics? runDiagnostics,
  DateTime? generatedAt,
}) {
  return [
    'Aqli Edge chat diagnostics',
    'generatedAt: ${(generatedAt ?? DateTime.now()).toIso8601String()}',
    'runMode: ${runMode.label}',
    'runInput: ${runInputSummary(runMode: runMode, ttsOutputMode: ttsOutputMode, prompt: prompt, voice: voice, sttAudioPathState: sttAudioPathState, visionImagePathState: visionImagePathState)}',
    'ttsOutputMode: ${ttsOutputMode.label}',
    'maxGeneratedTokens: $maxGeneratedTokens',
    'promptChars: ${prompt.length}',
    'prompt: ${_preview(prompt)}',
    'voice: ${_valueOrNone(voice)}',
    'sttAudioPath: ${_valueOrNone(sttAudioPathState.path)}',
    'sttAudioStatus: ${_valueOrNone(sttAudioPathState.status)}',
    if (sttAudioPathState.fileSizeBytes != null)
      'sttAudioBytes: ${sttAudioPathState.fileSizeBytes}',
    'sttAudioReady: ${sttAudioPathState.ready}',
    'sttAudioReadyInSandbox: ${sttAudioPathState.readyInAppSandbox}',
    'sttAudioWillImport: ${sttAudioPathState.willImportForNative}',
    if (sttAudioPathState.blockReason != null)
      'sttAudioBlockReason: ${sttAudioPathState.blockReason}',
    'visionImagePath: ${_valueOrNone(visionImagePathState.path)}',
    'visionImageStatus: ${_valueOrNone(visionImagePathState.status)}',
    if (visionImagePathState.fileSizeBytes != null)
      'visionImageBytes: ${visionImagePathState.fileSizeBytes}',
    'visionImageReady: ${visionImagePathState.ready}',
    'visionImageReadyInSandbox: ${visionImagePathState.readyInAppSandbox}',
    'visionImageWillImport: ${visionImagePathState.willImportForNative}',
    if (visionImagePathState.blockReason != null)
      'visionImageBlockReason: ${visionImagePathState.blockReason}',
    'running: $running',
    'pickingSttAudio: $pickingSttAudio',
    'pickingVisionImage: $pickingVisionImage',
    'messageCount: $messageCount',
    'runReadiness: ${_valueOrNone(runReadiness.summary)}',
    'runCanRun: ${runReadiness.canRun}',
    'willCheckModelBeforeRun: ${runReadiness.willCheckModelBeforeRun}',
    if (runReadiness.blockReason != null)
      'runBlockReason: ${runReadiness.blockReason}',
    'lastNativeRun:',
    indentNativeRunDiagnostics(runDiagnostics),
  ].join('\n');
}

String indentNativeRunDiagnostics(NativeRunDiagnostics? diagnostics) {
  final body = nativeRunDiagnosticsExportText(diagnostics);
  return body.split('\n').map((line) => '  $line').join('\n');
}

String nativeRunDiagnosticsExportText(NativeRunDiagnostics? diagnostics) {
  if (diagnostics == null || !diagnostics.hasAny) {
    return 'none';
  }
  final lines = <String>[
    if (diagnostics.promptSeed.isNotEmpty)
      'promptSeed: ${diagnostics.promptSeed}',
    if (diagnostics.inputPath.isNotEmpty) 'inputPath: ${diagnostics.inputPath}',
    if (diagnostics.inputPrompt.isNotEmpty)
      'inputPrompt: ${diagnostics.inputPrompt}',
    if (diagnostics.inputStatus.isNotEmpty)
      'inputStatus: ${diagnostics.inputStatus}',
    if (diagnostics.inputRecovery.isNotEmpty)
      'inputRecovery: ${diagnostics.inputRecovery}',
    if (diagnostics.promptPreview.isNotEmpty)
      'prompt: ${diagnostics.promptPreview}',
    if (diagnostics.generated.isNotEmpty) 'generated: ${diagnostics.generated}',
    if (diagnostics.stopTokens.isNotEmpty)
      'stopTokens: ${diagnostics.stopTokens}',
    if (diagnostics.decode.isNotEmpty) 'decode: ${diagnostics.decode}',
    if (diagnostics.candidates.isNotEmpty)
      'nextTokens: ${diagnostics.candidates.map(_candidateLabel).join(', ')}'
    else if (diagnostics.nextCandidates.isNotEmpty)
      'nextTokens: ${diagnostics.nextCandidates}',
    if (diagnostics.tokenizer.isNotEmpty) 'tokenizer: ${diagnostics.tokenizer}',
  ];
  return lines.join('\n');
}

String _candidateLabel(NativeTokenCandidate candidate) {
  return candidate.displayText;
}

String _preview(String value, {int maxChars = 280}) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) {
    return 'none';
  }
  if (trimmed.length <= maxChars) {
    return trimmed;
  }
  return '${trimmed.substring(0, maxChars)}...';
}

String _valueOrNone(String? value) {
  final trimmed = value?.trim();
  return trimmed == null || trimmed.isEmpty ? 'none' : trimmed;
}
