import 'package:flutter/material.dart';

enum GuardedActionButtonVariant { outlined, filled }

class GuardedActionButton extends StatelessWidget {
  const GuardedActionButton.outlined({
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.onPressed,
    super.key,
  }) : variant = GuardedActionButtonVariant.outlined;

  const GuardedActionButton.filled({
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.onPressed,
    super.key,
  }) : variant = GuardedActionButtonVariant.filled;

  final IconData icon;
  final String label;
  final String tooltip;
  final VoidCallback? onPressed;
  final GuardedActionButtonVariant variant;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: switch (variant) {
        GuardedActionButtonVariant.outlined => OutlinedButton.icon(
          onPressed: onPressed,
          icon: Icon(icon),
          label: Text(label),
        ),
        GuardedActionButtonVariant.filled => FilledButton.icon(
          onPressed: onPressed,
          icon: Icon(icon),
          label: Text(label),
        ),
      },
    );
  }
}
