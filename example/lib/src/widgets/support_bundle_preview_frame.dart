import 'package:flutter/material.dart';

class SupportBundlePreviewFrame extends StatelessWidget {
  const SupportBundlePreviewFrame({
    required this.child,
    this.padding = const EdgeInsets.all(12),
    this.minHeight = 120,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: SingleChildScrollView(
        padding: padding,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: minHeight),
          child: child,
        ),
      ),
    );
  }
}
