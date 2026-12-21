import 'package:flutter/material.dart';

import 'support_bundle_preview_content.dart';
import 'support_bundle_preview_dialog_actions.dart';
import 'support_bundle_preview_dialog_model.dart';
import 'support_bundle_section_callbacks.dart';
import 'support_bundle_section_scroll_controller.dart';

class SupportBundlePreviewDialogShell extends StatelessWidget {
  const SupportBundlePreviewDialogShell({
    required this.model,
    required this.sectionScrollController,
    this.onCopy,
    this.onCopySection,
    this.onSave,
    this.onSaveSection,
    super.key,
  });

  final SupportBundlePreviewDialogModel model;
  final SupportBundleSectionScrollController sectionScrollController;
  final VoidCallback? onCopy;
  final SupportBundleSectionCopyCallback? onCopySection;
  final VoidCallback? onSave;
  final SupportBundleSectionSaveCallback? onSaveSection;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Redacted support bundle'),
      content: SupportBundlePreviewContent(
        model: model,
        sectionScrollController: sectionScrollController,
        onCopySection: onCopySection,
        onSaveSection: onSaveSection,
      ),
      actions: buildSupportBundlePreviewDialogActions(
        context: context,
        onCopy: onCopy,
        onSave: onSave,
      ),
    );
  }
}
