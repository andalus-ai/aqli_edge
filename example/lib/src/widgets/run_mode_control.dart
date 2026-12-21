import 'package:flutter/material.dart';

import '../models/example_models.dart';

class RunModeControl extends StatelessWidget {
  const RunModeControl({
    required this.runMode,
    required this.onRunModeChanged,
    super.key,
  });

  final RunMode runMode;
  final ValueChanged<RunMode> onRunModeChanged;

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<RunMode>(
      segments: RunMode.values
          .map(
            (mode) => ButtonSegment<RunMode>(
              value: mode,
              label: Text(mode.label),
              icon: Icon(runModeIcon(mode)),
            ),
          )
          .toList(),
      selected: {runMode},
      onSelectionChanged: (selected) {
        onRunModeChanged(selected.first);
      },
    );
  }
}

IconData runModeIcon(RunMode mode) {
  return switch (mode) {
    RunMode.text => Icons.chat,
    RunMode.tts => Icons.volume_up,
    RunMode.stt => Icons.mic,
    RunMode.vision => Icons.visibility,
  };
}
