import 'dart:async';

import '../models/example_models.dart';
import 'native_operation_requests.dart';
import 'native_run_inputs.dart';

class NativeOperationPlanPreparation {
  const NativeOperationPlanPreparation({required this.inputs, this.operation});

  final NativeRunInputPreparation inputs;
  final NativeOperationRequestPlan? operation;

  bool get ready => inputs.ready && operation != null;

  bool get cancelled => inputs.cancelled;

  bool get stale => inputs.stale;

  String? get logLine => inputs.logLine;
}

Future<NativeOperationPlanPreparation> prepareNativeOperationPlan({
  required RunRequestSnapshot snapshot,
  required String modelPath,
  required FutureOr<String> Function() resolvePrompt,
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
  final inputs = await prepareNativeRunInputs(
    snapshot: snapshot,
    initialInputPath: initialInputPath,
    resolveTtsOutputPath: resolveTtsOutputPath,
    prepareSttInputPath: prepareSttInputPath,
    prepareVisionInputPath: prepareVisionInputPath,
    shouldContinue: shouldContinue,
    ttsCancelledLogLine: ttsCancelledLogLine,
    sttCancelledLogLine: sttCancelledLogLine,
    visionCancelledLogLine: visionCancelledLogLine,
  );
  if (!inputs.ready) {
    return NativeOperationPlanPreparation(inputs: inputs);
  }

  final prompt = await resolvePrompt();
  if (!_canContinue(shouldContinue)) {
    return const NativeOperationPlanPreparation(
      inputs: NativeRunInputPreparation(
        status: NativeRunInputPreparationStatus.stale,
      ),
    );
  }

  return NativeOperationPlanPreparation(
    inputs: inputs,
    operation: NativeOperationRequestPlan(
      snapshot: snapshot,
      prompt: prompt,
      modelPath: modelPath,
      inputPath: inputs.inputPath,
      outputPath: inputs.outputPath,
    ),
  );
}

bool _canContinue(bool Function()? shouldContinue) {
  return shouldContinue == null || shouldContinue();
}
