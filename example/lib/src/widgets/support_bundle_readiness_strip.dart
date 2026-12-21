import 'package:flutter/material.dart';

import '../services/support_bundle_readiness.dart';

class SupportBundleReadinessStrip extends StatelessWidget {
  const SupportBundleReadinessStrip({
    required this.label,
    required this.items,
    super.key,
  });

  final String label;
  final List<SupportBundleReadinessItem> items;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      child: Tooltip(
        message: label,
        child: Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            for (final item in items) _SupportBundleReadinessItemView(item),
          ],
        ),
      ),
    );
  }
}

class _SupportBundleReadinessItemView extends StatelessWidget {
  const _SupportBundleReadinessItemView(this.item);

  final SupportBundleReadinessItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = _readinessToneColor(theme, item.tone);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        border: Border.all(color: color.withValues(alpha: 0.38)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(_readinessToneIcon(item.tone), size: 14, color: color),
            const SizedBox(width: 4),
            Text(
              item.label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Color _readinessToneColor(ThemeData theme, SupportBundleReadinessTone tone) {
  return switch (tone) {
    SupportBundleReadinessTone.ready => theme.colorScheme.primary,
    SupportBundleReadinessTone.blocked => theme.colorScheme.error,
    SupportBundleReadinessTone.warning => theme.colorScheme.tertiary,
    SupportBundleReadinessTone.neutral => theme.colorScheme.onSurfaceVariant,
  };
}

IconData _readinessToneIcon(SupportBundleReadinessTone tone) {
  return switch (tone) {
    SupportBundleReadinessTone.ready => Icons.check_circle,
    SupportBundleReadinessTone.blocked => Icons.error,
    SupportBundleReadinessTone.warning => Icons.warning_amber_rounded,
    SupportBundleReadinessTone.neutral => Icons.info,
  };
}
