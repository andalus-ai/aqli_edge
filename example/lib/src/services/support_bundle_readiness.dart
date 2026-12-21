enum SupportBundleReadinessTone { ready, blocked, warning, neutral }

class SupportBundleReadinessInput {
  const SupportBundleReadinessInput({
    this.runtimeCapabilitiesSummary,
    this.runtimeCapabilityNextStep,
    this.modelNativeNextStep,
    this.modelAdapterNextStep,
    this.chatRunMode,
    this.chatCanRun,
    this.nativeSmokeStatus,
    this.mediaCacheEntries = const [],
  });

  final String? runtimeCapabilitiesSummary;
  final String? runtimeCapabilityNextStep;
  final String? modelNativeNextStep;
  final String? modelAdapterNextStep;
  final String? chatRunMode;
  final bool? chatCanRun;
  final String? nativeSmokeStatus;
  final List<SupportBundleReadinessMediaCacheEntry> mediaCacheEntries;
}

class SupportBundleReadinessMediaCacheEntry {
  const SupportBundleReadinessMediaCacheEntry({this.canClean, this.cleaning});

  final bool? canClean;
  final bool? cleaning;
}

class SupportBundleReadinessItem {
  const SupportBundleReadinessItem({
    required this.area,
    required this.label,
    required this.tone,
  });

  final String area;
  final String label;
  final SupportBundleReadinessTone tone;
}

class SupportBundleReadinessSummary {
  SupportBundleReadinessSummary({
    required Iterable<SupportBundleReadinessItem> items,
  }) : items = List.unmodifiable(items);

  final List<SupportBundleReadinessItem> items;

  String get label =>
      'Readiness: ${items.map((item) => item.label).join(' | ')}';
}

SupportBundleReadinessSummary? summarizeSupportBundleReadiness(
  SupportBundleReadinessInput input,
) {
  final items = <SupportBundleReadinessItem>[];

  void add(SupportBundleReadinessItem? item) {
    if (item != null) {
      items.add(item);
    }
  }

  add(
    _runtimeReadinessItem(
      summary: input.runtimeCapabilitiesSummary,
      nextStep: input.runtimeCapabilityNextStep,
    ),
  );
  add(
    _modelReadinessItem(
      nativeNextStep: input.modelNativeNextStep,
      adapterNextStep: input.modelAdapterNextStep,
      nativeSmokeStatus: input.nativeSmokeStatus,
    ),
  );
  add(_chatReadinessItem(runMode: input.chatRunMode, canRun: input.chatCanRun));
  add(_mediaCacheReadinessItem(input.mediaCacheEntries));

  if (items.isEmpty) {
    return null;
  }
  return SupportBundleReadinessSummary(items: items);
}

bool hasBlockedRuntimeCapabilities(String? value) {
  final summary = value?.trim();
  if (summary == null || summary.isEmpty) {
    return false;
  }
  return RegExp(
    r'\b[1-9]\d* blocked\b',
    caseSensitive: false,
  ).hasMatch(summary);
}

SupportBundleReadinessItem? _runtimeReadinessItem({
  String? summary,
  String? nextStep,
}) {
  final summaryText = summary?.trim();
  final nextStepText = nextStep?.trim();
  if (nextStepText != null && nextStepText.isNotEmpty) {
    return const SupportBundleReadinessItem(
      area: 'runtime',
      label: 'runtime blocked',
      tone: SupportBundleReadinessTone.blocked,
    );
  }
  if (summaryText == null || summaryText.isEmpty) {
    return null;
  }
  if (hasBlockedRuntimeCapabilities(summaryText)) {
    return const SupportBundleReadinessItem(
      area: 'runtime',
      label: 'runtime blocked',
      tone: SupportBundleReadinessTone.blocked,
    );
  }
  return const SupportBundleReadinessItem(
    area: 'runtime',
    label: 'runtime ready',
    tone: SupportBundleReadinessTone.ready,
  );
}

SupportBundleReadinessItem? _modelReadinessItem({
  String? nativeNextStep,
  String? adapterNextStep,
  String? nativeSmokeStatus,
}) {
  final hasModelNextStep =
      _hasText(nativeNextStep) || _hasText(adapterNextStep);
  if (hasModelNextStep) {
    return const SupportBundleReadinessItem(
      area: 'model',
      label: 'model needs work',
      tone: SupportBundleReadinessTone.warning,
    );
  }

  final status = nativeSmokeStatus?.trim().toLowerCase();
  if (status == null || status.isEmpty) {
    return null;
  }
  return switch (status) {
    'passed' || 'ready' => const SupportBundleReadinessItem(
      area: 'model',
      label: 'model ready',
      tone: SupportBundleReadinessTone.ready,
    ),
    'blocked' ||
    'failed' ||
    'needs-attention' => const SupportBundleReadinessItem(
      area: 'model',
      label: 'model blocked',
      tone: SupportBundleReadinessTone.blocked,
    ),
    _ => const SupportBundleReadinessItem(
      area: 'model',
      label: 'model unchecked',
      tone: SupportBundleReadinessTone.neutral,
    ),
  };
}

SupportBundleReadinessItem? _chatReadinessItem({
  String? runMode,
  bool? canRun,
}) {
  if (!_hasText(runMode) && canRun == null) {
    return null;
  }
  return switch (canRun) {
    true => const SupportBundleReadinessItem(
      area: 'chat',
      label: 'chat ready',
      tone: SupportBundleReadinessTone.ready,
    ),
    false => const SupportBundleReadinessItem(
      area: 'chat',
      label: 'chat blocked',
      tone: SupportBundleReadinessTone.blocked,
    ),
    null => const SupportBundleReadinessItem(
      area: 'chat',
      label: 'chat unchecked',
      tone: SupportBundleReadinessTone.neutral,
    ),
  };
}

SupportBundleReadinessItem? _mediaCacheReadinessItem(
  List<SupportBundleReadinessMediaCacheEntry> entries,
) {
  if (entries.isEmpty) {
    return null;
  }
  if (entries.any((entry) => entry.cleaning == true)) {
    return const SupportBundleReadinessItem(
      area: 'media',
      label: 'media cleanup running',
      tone: SupportBundleReadinessTone.neutral,
    );
  }
  if (entries.any((entry) => entry.canClean == true)) {
    return const SupportBundleReadinessItem(
      area: 'media',
      label: 'media cleanup available',
      tone: SupportBundleReadinessTone.warning,
    );
  }
  return const SupportBundleReadinessItem(
    area: 'media',
    label: 'media clean',
    tone: SupportBundleReadinessTone.ready,
  );
}

bool _hasText(String? value) {
  return value != null && value.trim().isNotEmpty;
}
