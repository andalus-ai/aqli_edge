enum SupportBundlePreviewActionTone { status, warning, action, neutral }

class SupportBundlePreviewActionItem {
  const SupportBundlePreviewActionItem({
    required this.label,
    required this.tone,
    this.primaryCandidate = true,
  });

  final String label;
  final SupportBundlePreviewActionTone tone;
  final bool primaryCandidate;
}

class SupportBundlePreviewActionGroup {
  const SupportBundlePreviewActionGroup({
    required this.title,
    required this.tone,
    required this.items,
  });

  final String title;
  final SupportBundlePreviewActionTone tone;
  final List<SupportBundlePreviewActionItem> items;

  int get count => items.length;

  String get countLabel => count == 1 ? '1 item' : '$count items';

  String get titleWithCount => '$title ($countLabel)';
}
