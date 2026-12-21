import 'package:flutter/material.dart';

import '../services/support_bundle_preview.dart';
import 'support_bundle_section_callbacks.dart';

class SupportBundlePreviewBody extends StatelessWidget {
  const SupportBundlePreviewBody({
    required this.document,
    required this.sectionKeys,
    required this.onCopySection,
    required this.onSaveSection,
    super.key,
  });

  final SupportBundlePreviewDocument document;
  final List<GlobalKey> sectionKeys;
  final SupportBundleSectionCopyCallback? onCopySection;
  final SupportBundleSectionSaveCallback? onSaveSection;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final monoStyle = theme.textTheme.bodySmall?.copyWith(
      fontFamily: 'monospace',
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var index = 0; index < document.sections.length; index++) ...[
          if (index > 0) const SizedBox(height: 12),
          Row(
            key: sectionKeys[index],
            children: [
              Expanded(
                child: Text(
                  '## ${document.sections[index].title}',
                  style: monoStyle?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              if (onCopySection != null)
                IconButton(
                  tooltip: 'Copy ${document.sections[index].title} section',
                  icon: const Icon(Icons.content_copy, size: 18),
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    onCopySection!(
                      document.sections[index].title,
                      document.sections[index].text,
                    );
                  },
                ),
              if (onSaveSection != null)
                IconButton(
                  tooltip: 'Save ${document.sections[index].title} section',
                  icon: const Icon(Icons.save_alt, size: 18),
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    onSaveSection!(
                      document.sections[index].title,
                      document.sections[index].text,
                    );
                  },
                ),
            ],
          ),
          if (document.sections[index].body.isNotEmpty) ...[
            const SizedBox(height: 4),
            SelectableText(document.sections[index].body, style: monoStyle),
          ],
        ],
      ],
    );
  }
}
