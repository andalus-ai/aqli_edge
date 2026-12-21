import 'package:flutter/material.dart';

import 'support_bundle_preview_body.dart';
import 'support_bundle_preview_dialog_model.dart';
import 'support_bundle_preview_frame.dart';
import 'support_bundle_preview_header.dart';
import 'support_bundle_section_callbacks.dart';
import 'support_bundle_section_jump_chips.dart';
import 'support_bundle_section_scroll_controller.dart';

class SupportBundlePreviewContent extends StatelessWidget {
  const SupportBundlePreviewContent({
    required this.model,
    required this.sectionScrollController,
    required this.onCopySection,
    required this.onSaveSection,
    this.width = 720,
    super.key,
  });

  final SupportBundlePreviewDialogModel model;
  final SupportBundleSectionScrollController sectionScrollController;
  final SupportBundleSectionCopyCallback? onCopySection;
  final SupportBundleSectionSaveCallback? onSaveSection;
  final double width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SupportBundlePreviewHeader(
            summary: model.summary,
            triageSection: model.triageSection,
            onCopySection: onCopySection,
            onSaveSection: onSaveSection,
          ),
          const SizedBox(height: 8),
          if (model.hasSections) ...[
            SupportBundleSectionJumpChips(
              sections: model.sections,
              onJumpToSection: sectionScrollController.jumpToSection,
            ),
            const SizedBox(height: 8),
          ],
          Flexible(
            child: SupportBundlePreviewFrame(
              child: SupportBundlePreviewBody(
                document: model.document,
                sectionKeys: sectionScrollController.sectionKeys,
                onCopySection: onCopySection,
                onSaveSection: onSaveSection,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
