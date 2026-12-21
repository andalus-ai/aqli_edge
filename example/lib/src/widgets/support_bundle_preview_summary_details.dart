import 'package:flutter/material.dart';

import '../services/support_bundle_preview.dart';
import 'support_bundle_readiness_strip.dart';
import 'support_bundle_section_callbacks.dart';

bool hasSupportBundlePreviewSummaryDetails(
  SupportBundlePreviewSummary summary,
) {
  return summary.actionGroups.isNotEmpty ||
      summary.readinessSummaryLabel != null ||
      summary.triageLabel != null ||
      summary.primaryTriageLabel != null;
}

class SupportBundlePreviewSummaryDetails extends StatelessWidget {
  const SupportBundlePreviewSummaryDetails({
    required this.summary,
    required this.triageSection,
    required this.onCopySection,
    required this.onSaveSection,
    super.key,
  });

  final SupportBundlePreviewSummary summary;
  final SupportBundlePreviewSection? triageSection;
  final SupportBundleSectionCopyCallback? onCopySection;
  final SupportBundleSectionSaveCallback? onSaveSection;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final actionGroups = summary.actionGroups;
    final readinessItems = summary.readinessItems;
    final readinessSummaryLabel = summary.readinessSummaryLabel;
    final hasReadiness =
        readinessItems.isNotEmpty && readinessSummaryLabel != null;
    final triageLabel = summary.triageLabel;
    final primaryTriageLabel = summary.primaryTriageLabel;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (hasReadiness)
          SupportBundleReadinessStrip(
            label: readinessSummaryLabel,
            items: readinessItems,
          ),
        if (triageLabel != null)
          Padding(
            padding: EdgeInsets.only(top: hasReadiness ? 6 : 0),
            child: Text(
              triageLabel,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurface,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        if (primaryTriageLabel != null)
          Padding(
            padding: EdgeInsets.only(
              top: !hasReadiness && triageLabel == null ? 0 : 4,
            ),
            child: Text(
              primaryTriageLabel,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.error,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        if (triageSection != null &&
            (onCopySection != null || onSaveSection != null))
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                if (onCopySection != null)
                  Tooltip(
                    message: 'Copy Triage section',
                    child: TextButton.icon(
                      onPressed: () {
                        onCopySection!(
                          triageSection!.title,
                          triageSection!.text,
                        );
                      },
                      icon: const Icon(Icons.content_copy, size: 16),
                      label: const Text('Copy triage'),
                    ),
                  ),
                if (onSaveSection != null)
                  Tooltip(
                    message: 'Save Triage section',
                    child: TextButton.icon(
                      onPressed: () {
                        onSaveSection!(
                          triageSection!.title,
                          triageSection!.text,
                        );
                      },
                      icon: const Icon(Icons.save_alt, size: 16),
                      label: const Text('Save triage'),
                    ),
                  ),
              ],
            ),
          ),
        for (var groupIndex = 0; groupIndex < actionGroups.length; groupIndex++)
          Padding(
            padding: EdgeInsets.only(
              top:
                  groupIndex == 0 &&
                      !hasReadiness &&
                      triageLabel == null &&
                      primaryTriageLabel == null
                  ? 0
                  : 8,
            ),
            child: _SupportBundlePreviewActionGroupView(
              group: actionGroups[groupIndex],
            ),
          ),
      ],
    );
  }
}

class _SupportBundlePreviewActionGroupView extends StatelessWidget {
  const _SupportBundlePreviewActionGroupView({required this.group});

  final SupportBundlePreviewActionGroup group;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          group.titleWithCount,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w700,
          ),
        ),
        for (final item in group.items)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              item.label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: _summaryActionToneColor(theme, item.tone),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
      ],
    );
  }
}

Color _summaryActionToneColor(
  ThemeData theme,
  SupportBundlePreviewActionTone tone,
) {
  return switch (tone) {
    SupportBundlePreviewActionTone.status => theme.colorScheme.primary,
    SupportBundlePreviewActionTone.warning => theme.colorScheme.error,
    SupportBundlePreviewActionTone.action => theme.colorScheme.error,
    SupportBundlePreviewActionTone.neutral =>
      theme.colorScheme.onSurfaceVariant,
  };
}
