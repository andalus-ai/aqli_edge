class SupportBundlePreviewMediaCacheItem {
  const SupportBundlePreviewMediaCacheItem({
    required this.title,
    this.status,
    this.canClean,
    this.cleanup,
    this.cleaning,
  });

  final String title;
  final String? status;
  final bool? canClean;
  final String? cleanup;
  final bool? cleaning;

  String? get label {
    return _mediaCacheLabel(
      title: title,
      status: status,
      canClean: canClean,
      cleanup: cleanup,
      cleaning: cleaning,
    );
  }
}

String? _mediaCacheLabel({
  required String title,
  required String? status,
  required bool? canClean,
  required String? cleanup,
  required bool? cleaning,
}) {
  final statusText = status?.trim();
  final cleanupText = cleanup?.trim();
  if ((statusText == null || statusText.isEmpty) &&
      canClean == null &&
      (cleanupText == null || cleanupText.isEmpty) &&
      cleaning == null) {
    return null;
  }

  final cleanupState = switch ((cleaning, canClean)) {
    (true, _) => 'cleanup running',
    (_, true) when cleanupText != null && cleanupText.isNotEmpty =>
      'cleanup available: $cleanupText',
    (_, true) => 'cleanup available',
    (_, false) when cleanupText != null && cleanupText.isNotEmpty =>
      'cleanup idle: $cleanupText',
    (_, false) => 'cleanup idle',
    _ => 'cleanup unchecked',
  };
  return '${_mediaCacheStatusText(title: title, status: statusText)}; '
      '$cleanupState';
}

String _mediaCacheStatusText({required String title, required String? status}) {
  if (status == null || status.isEmpty) {
    return '$title: unknown';
  }
  if (status.toLowerCase().startsWith('${title.toLowerCase()}:')) {
    return status;
  }
  return '$title: $status';
}
