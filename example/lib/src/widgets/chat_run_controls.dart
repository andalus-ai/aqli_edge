import 'package:flutter/material.dart';

import '../models/example_models.dart';
import '../runtime/run_readiness.dart';
import 'info_row.dart';
import 'stacked_controls.dart';

/// Shows the active run input, readiness state, and run action button.
class ChatRunControls extends StatelessWidget {
  const ChatRunControls({
    required this.runMode,
    required this.promptController,
    required this.runInputSummary,
    required this.runReadiness,
    required this.running,
    required this.onRun,
    super.key,
  });

  final RunMode runMode;
  final TextEditingController promptController;
  final String runInputSummary;
  final RunReadinessState runReadiness;
  final bool running;
  final VoidCallback onRun;

  @override
  Widget build(BuildContext context) {
    final canStartRun = runReadiness.canRun && !running;
    final actionLabel = runActionButtonLabel(
      runMode: runMode,
      runReadiness: runReadiness,
      running: running,
    );

    return StackedControls(
      children: [
        if (runMode != RunMode.stt)
          TextField(
            controller: promptController,
            minLines: 2,
            maxLines: 4,
            decoration: InputDecoration(
              border: const OutlineInputBorder(),
              labelText: _promptLabel(runMode),
            ),
            onSubmitted: (_) {
              if (canStartRun) {
                onRun();
              }
            },
          ),
        InfoRow(label: 'Run input', value: runInputSummary),
        InfoRow(label: 'Run readiness', value: runReadiness.summary),
        Tooltip(
          message: runReadiness.summary,
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: canStartRun ? onRun : null,
              icon: Icon(_runButtonIcon(runMode)),
              label: Text(actionLabel),
            ),
          ),
        ),
      ],
    );
  }
}

IconData _runButtonIcon(RunMode mode) {
  return switch (mode) {
    RunMode.text => Icons.send,
    RunMode.tts => Icons.volume_up,
    RunMode.stt => Icons.mic,
    RunMode.vision => Icons.visibility,
  };
}

String _promptLabel(RunMode mode) {
  return switch (mode) {
    RunMode.vision => 'Vision prompt',
    _ => 'Prompt',
  };
}
