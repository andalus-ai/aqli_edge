import 'package:flutter/material.dart';
import 'package:aqli_edge/aqli_edge.dart';

import '../models/example_models.dart';
import 'stacked_controls.dart';

class ModelSourceControls extends StatelessWidget {
  const ModelSourceControls({
    required this.modelSource,
    required this.selectedFormat,
    required this.onModelSourceChanged,
    required this.onFormatChanged,
    super.key,
  });

  final ModelSource modelSource;
  final AqliEdgeModelFormat selectedFormat;
  final ValueChanged<ModelSource> onModelSourceChanged;
  final ValueChanged<AqliEdgeModelFormat> onFormatChanged;

  @override
  Widget build(BuildContext context) {
    return StackedControls(
      children: [
        SegmentedButton<ModelSource>(
          segments: ModelSource.values
              .map(
                (source) => ButtonSegment<ModelSource>(
                  value: source,
                  label: Text(source.label),
                  icon: Icon(_iconForSource(source)),
                ),
              )
              .toList(),
          selected: {modelSource},
          onSelectionChanged: (selected) {
            onModelSourceChanged(selected.first);
          },
        ),
        DropdownButtonFormField<AqliEdgeModelFormat>(
          key: ValueKey(selectedFormat),
          initialValue: selectedFormat,
          decoration: const InputDecoration(labelText: 'Format'),
          items: AqliEdgeModelFormat.values
              .map(
                (format) =>
                    DropdownMenuItem(value: format, child: Text(format.value)),
              )
              .toList(),
          onChanged: (format) {
            if (format != null) {
              onFormatChanged(format);
            }
          },
        ),
      ],
    );
  }

  IconData _iconForSource(ModelSource source) {
    return switch (source) {
      ModelSource.local => Icons.folder_open,
      ModelSource.huggingFace => Icons.cloud_download,
      ModelSource.kaggle => Icons.dataset,
    };
  }
}
