import '../models/example_models.dart';
import '../services/stt_audio_files.dart';
import '../services/vision_image_files.dart';

String runInputSummary({
  required RunMode runMode,
  required TtsOutputMode ttsOutputMode,
  required String prompt,
  required String voice,
  required SttAudioPathState sttAudioPathState,
  required VisionImagePathState visionImagePathState,
}) {
  return switch (runMode) {
    RunMode.text => _promptSummary(prompt),
    RunMode.tts =>
      '${_promptSummary(prompt)}; voice: ${_valueOrNone(voice)}; '
          'output: ${ttsOutputMode.label}',
    RunMode.stt =>
      'Audio: ${_mediaStateSummary(status: sttAudioPathState.status, blockReason: sttAudioPathState.blockReason, readyInAppSandbox: sttAudioPathState.readyInAppSandbox, willImportForNative: sttAudioPathState.willImportForNative)}',
    RunMode.vision =>
      'Image: ${_mediaStateSummary(status: visionImagePathState.status, blockReason: visionImagePathState.blockReason, readyInAppSandbox: visionImagePathState.readyInAppSandbox, willImportForNative: visionImagePathState.willImportForNative)}; ${_promptSummary(prompt)}',
  };
}

String _promptSummary(String value) {
  final prompt = value.trim();
  if (prompt.isEmpty) {
    return 'Prompt empty';
  }
  return 'Prompt ready: ${_countLabel(prompt.length, 'char')}';
}

String _mediaStateSummary({
  required String status,
  required String? blockReason,
  bool readyInAppSandbox = false,
  bool willImportForNative = false,
}) {
  final cleanedStatus = _valueOrNone(status);
  final reason = blockReason?.trim();
  final nativeAccess = _nativeAccessSummary(
    readyInAppSandbox: readyInAppSandbox,
    willImportForNative: willImportForNative,
  );
  final parts = <String>[cleanedStatus];
  if (reason != null && reason.isNotEmpty && reason != cleanedStatus) {
    parts.add(reason);
  }
  if (nativeAccess.isNotEmpty) {
    parts.add(nativeAccess);
  }
  return parts.join('; ');
}

String _nativeAccessSummary({
  required bool readyInAppSandbox,
  required bool willImportForNative,
}) {
  if (willImportForNative) {
    return 'native: will import';
  }
  if (readyInAppSandbox) {
    return 'native: sandboxed';
  }
  return '';
}

String _countLabel(int count, String singular) {
  final suffix = count == 1 ? '' : 's';
  return '$count $singular$suffix';
}

String _valueOrNone(String value) {
  final trimmed = value.trim();
  return trimmed.isEmpty ? 'none' : trimmed;
}
