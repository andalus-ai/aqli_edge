import 'package:flutter/material.dart';

import 'support_bundle_preview_dialog_model.dart';
import 'support_bundle_preview_dialog_shell.dart';
import 'support_bundle_section_callbacks.dart';
import 'support_bundle_section_scroll_controller.dart';

class SupportBundlePreviewDialog extends StatefulWidget {
  const SupportBundlePreviewDialog({
    required this.bundleText,
    this.onCopy,
    this.onCopySection,
    this.onSave,
    this.onSaveSection,
    super.key,
  });

  final String bundleText;
  final VoidCallback? onCopy;
  final SupportBundleSectionCopyCallback? onCopySection;
  final VoidCallback? onSave;
  final SupportBundleSectionSaveCallback? onSaveSection;

  @override
  State<SupportBundlePreviewDialog> createState() =>
      _SupportBundlePreviewDialogState();
}

class _SupportBundlePreviewDialogState
    extends State<SupportBundlePreviewDialog> {
  late final SupportBundlePreviewDialogModel _model;
  late final SupportBundleSectionScrollController _sectionScrollController;

  @override
  void initState() {
    super.initState();
    _model = SupportBundlePreviewDialogModel.fromText(widget.bundleText);
    _sectionScrollController = SupportBundleSectionScrollController.forSections(
      _model.sections,
    );
  }

  @override
  Widget build(BuildContext context) {
    return SupportBundlePreviewDialogShell(
      model: _model,
      sectionScrollController: _sectionScrollController,
      onCopy: widget.onCopy,
      onCopySection: widget.onCopySection,
      onSave: widget.onSave,
      onSaveSection: widget.onSaveSection,
    );
  }
}

Future<void> showSupportBundlePreviewDialog({
  required BuildContext context,
  required String bundleText,
  VoidCallback? onCopy,
  SupportBundleSectionCopyCallback? onCopySection,
  VoidCallback? onSave,
  SupportBundleSectionSaveCallback? onSaveSection,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => SupportBundlePreviewDialog(
      bundleText: bundleText,
      onCopy: onCopy,
      onCopySection: onCopySection,
      onSave: onSave,
      onSaveSection: onSaveSection,
    ),
  );
}
