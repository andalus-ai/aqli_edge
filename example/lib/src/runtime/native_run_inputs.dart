import 'dart:async';

import '../models/example_models.dart';
import 'native_operation_requests.dart';

enum NativeRunInputPreparationStatus { ready, cancelled, stale }

class NativeRunInputPreparation {
  const NativeRunInputPreparation({
    required this.status,
    this.inputPath,
    this.outputPath,
    this.logLine,
  });

  final NativeRunInputPreparationStatus status;
  final String? inputPath;
  final String? outputPath;
  final String? logLine;

  bool get ready => status == NativeRunInputPreparationStatus.ready;

  bool get cancelled => status == NativeRunInputPreparationStatus.cancelled;

  bool get stale => status == NativeRunInputPreparationStatus.stale;
}

Future<NativeRunInputPreparation> prepareNativeRunInputs({
  required RunRequestSnapshot snapshot,
  required String? initialInputPath,
  required FutureOr<String?> Function(TtsOutputMode outputMode)
  resolveTtsOutputPath,
  required FutureOr<String?> Function() prepareSttInputPath,
  required FutureOr<String?> Function() prepareVisionInputPath,
  bool Function()? shouldContinue,
  String ttsCancelledLogLine = 'TTS output selection cancelled',
  String sttCancelledLogLine = 'STT audio selection cancelled',
  String visionCancelledLogLine = 'Vision image selection cancelled',
}) async {
  var inputPath = initialInputPath;
  String? outputPath;

  if (snapshot.isTts) {
    outputPath = await resolveTtsOutputPath(snapshot.ttsOutputMode);
    if (!_canContinue(shouldContinue)) {
      return const NativeRunInputPreparation(
        status: NativeRunInputPreparationStatus.stale,
      );
    }
    if (outputPath == null) {
      return NativeRunInputPreparation(
        status: NativeRunInputPreparationStatus.cancelled,
        inputPath: inputPath,
        logLine: ttsCancelledLogLine,
      );
    }
  } else if (snapshot.isStt) {
    final audioPath = await prepareSttInputPath();
    if (!_canContinue(shouldContinue)) {
      return const NativeRunInputPreparation(
        status: NativeRunInputPreparationStatus.stale,
      );
    }
    if (audioPath == null) {
      return NativeRunInputPreparation(
        status: NativeRunInputPreparationStatus.cancelled,
        inputPath: inputPath,
        logLine: sttCancelledLogLine,
      );
    }
    inputPath = audioPath;
  } else if (snapshot.isVision) {
    final imagePath = await prepareVisionInputPath();
    if (!_canContinue(shouldContinue)) {
      return const NativeRunInputPreparation(
        status: NativeRunInputPreparationStatus.stale,
      );
    }
    if (imagePath == null) {
      return NativeRunInputPreparation(
        status: NativeRunInputPreparationStatus.cancelled,
        inputPath: inputPath,
        logLine: visionCancelledLogLine,
      );
    }
    inputPath = imagePath;
  }

  return NativeRunInputPreparation(
    status: NativeRunInputPreparationStatus.ready,
    inputPath: inputPath,
    outputPath: outputPath,
  );
}

String nativeRunInputFailureMessage({
  required RunMode runMode,
  required String message,
}) {
  return switch (runMode) {
    RunMode.text => 'Run input is not usable: $message',
    RunMode.tts => 'TTS output is not usable: $message',
    RunMode.stt => 'STT audio is not usable: $message',
    RunMode.vision => 'Vision image is not usable: $message',
  };
}

bool _canContinue(bool Function()? shouldContinue) {
  return shouldContinue == null || shouldContinue();
}
