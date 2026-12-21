import 'package:flutter/material.dart';

import 'info_row.dart';
import 'stacked_controls.dart';

class LocalModelControls extends StatelessWidget {
  const LocalModelControls({
    required this.pickingModel,
    required this.pickingModelDirectory,
    required this.pickingTokenizer,
    required this.importingLocalModel,
    required this.hasModelPath,
    required this.localImportStatus,
    required this.tokenizerImportStatus,
    required this.onChooseLocalModel,
    required this.onChooseLocalModelDirectory,
    required this.onChooseTokenizer,
    super.key,
  });

  final bool pickingModel;
  final bool pickingModelDirectory;
  final bool pickingTokenizer;
  final bool importingLocalModel;
  final bool hasModelPath;
  final String localImportStatus;
  final String tokenizerImportStatus;
  final VoidCallback onChooseLocalModel;
  final VoidCallback onChooseLocalModelDirectory;
  final VoidCallback onChooseTokenizer;

  @override
  Widget build(BuildContext context) {
    return StackedControls(
      children: [
        FilledButton.icon(
          onPressed: pickingModel || importingLocalModel
              ? null
              : onChooseLocalModel,
          icon: const Icon(Icons.folder_open),
          label: Text(
            importingLocalModel
                ? 'Importing model'
                : pickingModel
                ? 'Opening picker'
                : 'Choose local model file',
          ),
        ),
        OutlinedButton.icon(
          onPressed: pickingModelDirectory || importingLocalModel
              ? null
              : onChooseLocalModelDirectory,
          icon: const Icon(Icons.folder_copy),
          label: Text(
            importingLocalModel
                ? 'Importing model'
                : pickingModelDirectory
                ? 'Opening folder'
                : 'Choose existing model folder',
          ),
        ),
        if (importingLocalModel) const LinearProgressIndicator(),
        InfoRow(label: 'Local import', value: localImportStatus),
        if (pickingTokenizer) const LinearProgressIndicator(),
        InfoRow(label: 'Tokenizer', value: tokenizerImportStatus),
        OutlinedButton.icon(
          onPressed: pickingTokenizer || !hasModelPath
              ? null
              : onChooseTokenizer,
          icon: const Icon(Icons.key),
          label: Text(
            pickingTokenizer
                ? 'Choosing tokenizer'
                : 'Import tokenizer.json (optional)',
          ),
        ),
      ],
    );
  }
}
