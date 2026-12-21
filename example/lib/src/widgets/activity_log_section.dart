import 'package:flutter/material.dart';

import '../models/example_models.dart';
import 'example_section.dart';

class ActivityLogSection extends StatelessWidget {
  const ActivityLogSection({
    required this.logs,
    this.maxEntries = 48,
    this.onCopySupportBundle,
    this.onPreviewSupportBundle,
    this.onSaveSupportBundle,
    this.onCopyLogs,
    this.onClearLogs,
    super.key,
  });

  final List<LogEntry> logs;
  final int maxEntries;
  final VoidCallback? onCopySupportBundle;
  final VoidCallback? onPreviewSupportBundle;
  final VoidCallback? onSaveSupportBundle;
  final VoidCallback? onCopyLogs;
  final VoidCallback? onClearLogs;

  @override
  Widget build(BuildContext context) {
    final entries = logs.reversed.take(maxEntries).toList();
    return ExampleSection(
      title: 'Activity log',
      actions: [
        IconButton(
          tooltip: 'Copy redacted support bundle',
          icon: const Icon(Icons.bug_report_outlined),
          onPressed: onCopySupportBundle,
        ),
        IconButton(
          tooltip: 'Preview redacted support bundle',
          icon: const Icon(Icons.visibility_outlined),
          onPressed: onPreviewSupportBundle,
        ),
        IconButton(
          tooltip: 'Save redacted support bundle',
          icon: const Icon(Icons.save_alt),
          onPressed: onSaveSupportBundle,
        ),
        IconButton(
          tooltip: 'Copy redacted activity log',
          icon: const Icon(Icons.content_copy),
          onPressed: entries.isEmpty ? null : onCopyLogs,
        ),
        IconButton(
          tooltip: 'Clear activity log',
          icon: const Icon(Icons.delete_outline),
          onPressed: entries.isEmpty ? null : onClearLogs,
        ),
      ],
      children: [
        Container(
          constraints: const BoxConstraints(minHeight: 160, maxHeight: 260),
          decoration: BoxDecoration(
            border: Border.all(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
            borderRadius: BorderRadius.circular(8),
          ),
          child: entries.isEmpty
              ? const Center(child: Text('No logs yet'))
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    final time = TimeOfDay.fromDateTime(entry.time);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: SelectableText(
                        '${time.format(context)}  ${entry.message}',
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
