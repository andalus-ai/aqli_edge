import 'package:flutter/material.dart';

import '../services/download_directories.dart';

class DownloadDirectoryChoiceDialog extends StatelessWidget {
  const DownloadDirectoryChoiceDialog({
    required this.defaultDirectoryPath,
    super.key,
  });

  final String defaultDirectoryPath;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Download directory'),
      content: SelectableText(defaultDirectoryPath),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.of(context).pop(DownloadDirectoryChoice.cancel);
          },
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () {
            Navigator.of(context).pop(DownloadDirectoryChoice.browse);
          },
          child: const Text('Browse'),
        ),
        FilledButton(
          onPressed: () {
            Navigator.of(context).pop(DownloadDirectoryChoice.useDefault);
          },
          child: const Text('Use default'),
        ),
      ],
    );
  }
}

Future<DownloadDirectoryChoice?> showDownloadDirectoryChoiceDialog({
  required BuildContext context,
  required String defaultDirectoryPath,
}) {
  return showDialog<DownloadDirectoryChoice>(
    context: context,
    builder: (context) {
      return DownloadDirectoryChoiceDialog(
        defaultDirectoryPath: defaultDirectoryPath,
      );
    },
  );
}
