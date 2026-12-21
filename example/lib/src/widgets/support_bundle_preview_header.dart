import 'package:flutter/material.dart';

import '../services/support_bundle_preview.dart';
import 'support_bundle_preview_summary_details.dart';
import 'support_bundle_section_callbacks.dart';

class SupportBundlePreviewHeader extends StatelessWidget {
  const SupportBundlePreviewHeader({
    required this.summary,
    required this.triageSection,
    required this.onCopySection,
    required this.onSaveSection,
    this.maxDetailsHeight = 160,
    super.key,
  });

  final SupportBundlePreviewSummary summary;
  final SupportBundlePreviewSection? triageSection;
  final SupportBundleSectionCopyCallback? onCopySection;
  final SupportBundleSectionSaveCallback? onSaveSection;
  final double maxDetailsHeight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasDetails = hasSupportBundlePreviewSummaryDetails(summary);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          summary.label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        if (hasDetails) ...[
          const SizedBox(height: 4),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxDetailsHeight),
            child: SingleChildScrollView(
              child: SupportBundlePreviewSummaryDetails(
                summary: summary,
                triageSection: triageSection,
                onCopySection: onCopySection,
                onSaveSection: onSaveSection,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
