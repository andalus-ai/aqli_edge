import 'package:flutter/material.dart';

import '../services/support_bundle_preview.dart';

typedef SupportBundleSectionJumpCallback = void Function(int index);

class SupportBundleSectionJumpChips extends StatelessWidget {
  const SupportBundleSectionJumpChips({
    required this.sections,
    required this.onJumpToSection,
    super.key,
  });

  final List<SupportBundlePreviewSection> sections;
  final SupportBundleSectionJumpCallback onJumpToSection;

  @override
  Widget build(BuildContext context) {
    if (sections.isEmpty) {
      return const SizedBox.shrink();
    }
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (var index = 0; index < sections.length; index++)
          ActionChip(
            tooltip: 'Jump to ${sections[index].title}',
            label: Text(sections[index].title),
            onPressed: () {
              onJumpToSection(index);
            },
          ),
      ],
    );
  }
}
