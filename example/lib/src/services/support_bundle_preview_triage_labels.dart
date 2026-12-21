import 'support_bundle_preview_triage_input.dart';

/// Builds stable human-readable labels for support bundle preview triage signals.
class SupportBundlePreviewTriageLabels {
  SupportBundlePreviewTriageLabels(this.input);

  final SupportBundlePreviewTriageInput input;

  late final String? nativeSmokeLabel = supportBundlePreviewPrefixedLabel(
    'Native smoke',
    input.nativeSmokeSummary,
  );

  late final String? nativeSmokeNextStepLabel =
      supportBundlePreviewPrefixedLabel(
        'Native smoke next',
        input.nativeSmokeNextStep,
      );

  late final String? nativeSmokeRuntimeNextStepLabel =
      supportBundlePreviewPrefixedLabel(
        'Native smoke runtime next',
        input.nativeSmokeRuntimeNextStep,
      );

  late final String? nativeSmokeReadinessNextStepLabel =
      supportBundlePreviewPrefixedLabel(
        'Native smoke readiness next',
        input.nativeSmokeReadinessNextStep,
      );

  late final String? nativeSmokeErrorLabel = supportBundlePreviewPrefixedLabel(
    'Native smoke error',
    input.nativeSmokeError,
  );

  late final String? runtimeCapabilitiesLabel =
      supportBundlePreviewPrefixedLabel(
        'Capabilities',
        input.runtimeCapabilitiesSummary,
      );

  late final String? runtimeCapabilityNextStepLabel =
      supportBundlePreviewPrefixedLabel(
        'Capability next',
        input.runtimeCapabilityNextStep,
      );

  late final String? runtimeDirectFfiCacheLabel =
      supportBundlePreviewPrefixedLabel(
        'Direct FFI cache',
        input.runtimeDirectFfiCache,
      );

  late final String? modelNativeNextStepLabel =
      supportBundlePreviewPrefixedLabel(
        'Model native next',
        input.modelNativeNextStep,
      );

  late final String? modelAdapterNextStepLabel =
      supportBundlePreviewPrefixedLabel(
        'Adapter next',
        input.modelAdapterNextStep,
      );

  late final String? chatRunLabel = _buildChatRunLabel();

  late final String? chatRunNextStepLabel = supportBundlePreviewPrefixedLabel(
    'Chat next',
    input.chatRunBlockReason,
  );

  late final String? sttAudioNextStepLabel = supportBundlePreviewPrefixedLabel(
    'STT audio next',
    input.sttAudioBlockReason,
  );

  late final String? visionImageNextStepLabel =
      supportBundlePreviewPrefixedLabel(
        'Vision image next',
        input.visionImageBlockReason,
      );

  late final String? lastNativeRunInputRecoveryLabel =
      supportBundlePreviewPrefixedLabel(
        'Last native run input recovery',
        input.lastNativeRunInputRecovery,
      );

  late final String? lastNativeRunTokenizerNextStepLabel =
      _buildLastNativeRunTokenizerNextStepLabel();

  late final String? nativeSmokeStatusLabel = _buildNativeSmokeStatusLabel();

  late final Map<String, String?> _mediaCacheLabelsByTitle =
      _buildMediaCacheLabelsByTitle();

  String? _buildChatRunLabel() {
    final mode = input.chatRunMode?.trim();
    if (mode == null || mode.isEmpty) {
      return null;
    }
    final canRun = input.chatCanRun;
    if (canRun == null) {
      return 'Chat run: $mode';
    }
    return 'Chat run: $mode ${canRun ? 'ready' : 'blocked'}';
  }

  String? _buildLastNativeRunTokenizerNextStepLabel() {
    final tokenizer = input.lastNativeRunTokenizer?.trim();
    if (!supportBundlePreviewLastNativeRunTokenizerNeedsAttention(tokenizer)) {
      return null;
    }
    return 'Last native run tokenizer: $tokenizer';
  }

  String? _buildNativeSmokeStatusLabel() {
    final status = input.nativeSmokeStatus?.trim();
    if (status == null || status.isEmpty) {
      return null;
    }
    return 'Native smoke status: ${status.replaceAll('-', ' ')}';
  }

  String? mediaCacheItemLabel(String title) {
    return _mediaCacheLabelsByTitle[title];
  }

  Map<String, String?> _buildMediaCacheLabelsByTitle() {
    final labels = <String, String?>{};
    for (final item in input.mediaCacheItems) {
      if (!labels.containsKey(item.title)) {
        labels[item.title] = item.label;
      }
    }
    return Map.unmodifiable(labels);
  }
}

String? supportBundlePreviewPrefixedLabel(String prefix, String? value) {
  final text = value?.trim();
  if (text == null || text.isEmpty) {
    return null;
  }
  return '$prefix: $text';
}

bool supportBundlePreviewLastNativeRunTokenizerNeedsAttention(String? value) {
  final normalized = value?.trim().toLowerCase();
  if (normalized == null || normalized.isEmpty) {
    return false;
  }
  return !normalized.startsWith('ready');
}
