import 'package:flutter/material.dart';

import '../services/model_library.dart';

/// Renders a saved model entry with source, format, and compatibility badges.
class SavedModelMenuItem extends StatelessWidget {
  const SavedModelMenuItem({required this.entry, super.key});

  final ModelLibraryEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: 48,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            modelLibraryEntryMenuLabel(entry),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            modelLibraryEntryCompatibilityLabel(entry),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// Renders a non-selectable saved model format group header.
class SavedModelMenuGroupHeader extends StatelessWidget {
  const SavedModelMenuGroupHeader({required this.label, super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.labelMedium?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
