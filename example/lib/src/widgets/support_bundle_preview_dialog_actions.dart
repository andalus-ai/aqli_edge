import 'package:flutter/material.dart';

List<Widget> buildSupportBundlePreviewDialogActions({
  required BuildContext context,
  VoidCallback? onCopy,
  VoidCallback? onSave,
}) {
  return [
    if (onCopy != null)
      TextButton.icon(
        onPressed: onCopy,
        icon: const Icon(Icons.content_copy),
        label: const Text('Copy redacted'),
      ),
    if (onSave != null)
      TextButton.icon(
        onPressed: onSave,
        icon: const Icon(Icons.save_alt),
        label: const Text('Save redacted'),
      ),
    TextButton(
      onPressed: () {
        Navigator.of(context).pop();
      },
      child: const Text('Close'),
    ),
  ];
}
