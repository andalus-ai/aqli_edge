import 'package:flutter/material.dart';

import 'guarded_action_button.dart';
import 'stacked_controls.dart';

class RemoteSourceHeaderControls extends StatelessWidget {
  const RemoteSourceHeaderControls({
    required this.sourceController,
    required this.sourceLabel,
    required this.resetLabel,
    required this.onSourceChanged,
    required this.onResetSource,
    this.resetTooltip,
    super.key,
  });

  final TextEditingController sourceController;
  final String sourceLabel;
  final String resetLabel;
  final ValueChanged<String> onSourceChanged;
  final VoidCallback onResetSource;
  final String? resetTooltip;

  @override
  Widget build(BuildContext context) {
    return StackedControls(
      children: [
        TextField(
          controller: sourceController,
          decoration: InputDecoration(
            border: const OutlineInputBorder(),
            labelText: sourceLabel,
          ),
          onChanged: onSourceChanged,
        ),
        GuardedActionButton.outlined(
          tooltip: resetTooltip ?? resetLabel,
          onPressed: onResetSource,
          icon: Icons.restart_alt,
          label: resetLabel,
        ),
      ],
    );
  }
}
