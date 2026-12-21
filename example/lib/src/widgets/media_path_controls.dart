import 'package:flutter/material.dart';

class MediaPathControls extends StatelessWidget {
  const MediaPathControls({
    required this.controller,
    required this.ready,
    required this.status,
    required this.unsupportedText,
    required this.labelText,
    required this.chooseTooltip,
    required this.clearTooltip,
    required this.cleanTooltip,
    required this.chooseIcon,
    required this.cleaningImports,
    required this.onPick,
    required this.onCleanImports,
    required this.onClear,
    this.cacheStatus,
    super.key,
  });

  final TextEditingController controller;
  final bool ready;
  final String status;
  final String? cacheStatus;
  final String unsupportedText;
  final String labelText;
  final String chooseTooltip;
  final String clearTooltip;
  final String cleanTooltip;
  final IconData chooseIcon;
  final bool cleaningImports;
  final VoidCallback? onPick;
  final VoidCallback? onCleanImports;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  border: const OutlineInputBorder(),
                  labelText: labelText,
                  helperText: ready ? status : null,
                  errorText: ready ? null : '$status. $unsupportedText',
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: chooseTooltip,
              onPressed: onPick,
              icon: Icon(chooseIcon),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: cleanTooltip,
              onPressed: onCleanImports,
              icon: Icon(
                cleaningImports
                    ? Icons.hourglass_top
                    : Icons.cleaning_services_outlined,
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: clearTooltip,
              onPressed: onClear,
              icon: const Icon(Icons.clear),
            ),
          ],
        ),
        if (cacheStatus != null) ...[
          const SizedBox(height: 4),
          Text(cacheStatus!, style: Theme.of(context).textTheme.bodySmall),
        ],
      ],
    );
  }
}
