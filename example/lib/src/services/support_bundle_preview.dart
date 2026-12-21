import 'dart:convert';

import 'media_cache_diagnostics.dart';
import 'support_bundle_preview_actions.dart';
import 'support_bundle_preview_document.dart';
import 'support_bundle_preview_extractors.dart';
import 'support_bundle_preview_media_cache.dart';
import 'support_bundle_preview_triage.dart';
import 'support_bundle_readiness.dart';

export 'support_bundle_preview_actions.dart';
export 'support_bundle_preview_document.dart';
export 'support_bundle_preview_extractors.dart';
export 'support_bundle_preview_media_cache.dart';
export 'support_bundle_preview_triage.dart';
export 'support_bundle_preview_triage_input.dart';
export 'support_bundle_preview_triage_labels.dart';

/// Extracts high-signal status, action, and diagnostic labels from a support bundle.
class SupportBundlePreviewSummary {
  const SupportBundlePreviewSummary({
    required this.generatedAt,
    required this.lines,
    required this.bytes,
    this.runtimeCapabilitiesSummary,
    this.runtimeCapabilityNextStep,
    this.runtimeDirectFfiCache,
    this.modelNativeNextStep,
    this.modelAdapterNextStep,
    this.chatRunMode,
    this.chatCanRun,
    this.chatRunBlockReason,
    this.sttAudioBlockReason,
    this.visionImageBlockReason,
    this.sttAudioCacheStatus,
    this.sttAudioCanClean,
    this.sttAudioCleanup,
    this.sttAudioCleaning,
    this.visionImageCacheStatus,
    this.visionImageCanClean,
    this.visionImageCleanup,
    this.visionImageCleaning,
    this.ttsPlaybackCacheStatus,
    this.ttsPlaybackCanClean,
    this.ttsPlaybackCleanup,
    this.ttsPlaybackCleaning,
    this.lastNativeRunInputRecovery,
    this.lastNativeRunTokenizer,
    this.explicitTriageLabel,
    this.explicitPrimaryTriageLabel,
    this.explicitActionItems = const [],
    this.nativeSmokeStatus,
    this.nativeSmokeSummary,
    this.nativeSmokeNextStep,
    this.nativeSmokeRuntimeNextStep,
    this.nativeSmokeReadinessNextStep,
    this.nativeSmokeError,
  });

  factory SupportBundlePreviewSummary.fromText(String text) {
    final document = SupportBundlePreviewDocument.fromText(text);
    return SupportBundlePreviewSummary.fromDocument(text, document);
  }

  factory SupportBundlePreviewSummary.fromDocument(
    String text,
    SupportBundlePreviewDocument document,
  ) {
    final sttAudioCache = supportBundlePreviewMediaCacheItemFromDiagnostics(
      document,
      sttAudioMediaCacheFields,
    );
    final visionImageCache = supportBundlePreviewMediaCacheItemFromDiagnostics(
      document,
      visionImageMediaCacheFields,
    );
    final ttsPlaybackCache = supportBundlePreviewMediaCacheItemFromDiagnostics(
      document,
      ttsPlaybackMediaCacheFields,
    );
    return SupportBundlePreviewSummary(
      generatedAt: supportBundlePreviewGeneratedAt(text) ?? 'unknown',
      lines: text.isEmpty ? 0 : text.split('\n').length,
      bytes: utf8.encode(text).length,
      runtimeCapabilitiesSummary: supportBundlePreviewSectionValue(
        document,
        sectionTitle: 'runtime',
        field: 'capabilities',
      ),
      runtimeCapabilityNextStep: supportBundlePreviewSectionValue(
        document,
        sectionTitle: 'runtime',
        field: 'capabilityNext',
      ),
      runtimeDirectFfiCache: supportBundlePreviewSectionValue(
        document,
        sectionTitle: 'runtime',
        field: 'directFfiCache',
      ),
      modelNativeNextStep: supportBundlePreviewModelValue(
        document,
        'nativeNext',
      ),
      modelAdapterNextStep: supportBundlePreviewModelValue(
        document,
        'adapterNext',
      ),
      chatRunMode: supportBundlePreviewChatDiagnosticsValue(
        document,
        'runMode',
      ),
      chatCanRun: supportBundlePreviewBool(
        supportBundlePreviewChatDiagnosticsValue(document, 'runCanRun'),
      ),
      chatRunBlockReason: supportBundlePreviewChatDiagnosticsValue(
        document,
        'runBlockReason',
      ),
      sttAudioBlockReason: supportBundlePreviewChatDiagnosticsValue(
        document,
        'sttAudioBlockReason',
      ),
      visionImageBlockReason: supportBundlePreviewChatDiagnosticsValue(
        document,
        'visionImageBlockReason',
      ),
      sttAudioCacheStatus: sttAudioCache.status,
      sttAudioCanClean: sttAudioCache.canClean,
      sttAudioCleanup: sttAudioCache.cleanup,
      sttAudioCleaning: sttAudioCache.cleaning,
      visionImageCacheStatus: visionImageCache.status,
      visionImageCanClean: visionImageCache.canClean,
      visionImageCleanup: visionImageCache.cleanup,
      visionImageCleaning: visionImageCache.cleaning,
      ttsPlaybackCacheStatus: ttsPlaybackCache.status,
      ttsPlaybackCanClean: ttsPlaybackCache.canClean,
      ttsPlaybackCleanup: ttsPlaybackCache.cleanup,
      ttsPlaybackCleaning: ttsPlaybackCache.cleaning,
      lastNativeRunInputRecovery: supportBundlePreviewLastNativeRunValue(
        document,
        'inputRecovery',
      ),
      lastNativeRunTokenizer: supportBundlePreviewLastNativeRunValue(
        document,
        'tokenizer',
      ),
      explicitTriageLabel: supportBundlePreviewTriageValue(document, 'summary'),
      explicitPrimaryTriageLabel: supportBundlePreviewTriageValue(
        document,
        'first',
      ),
      explicitActionItems: supportBundlePreviewTriageActionItems(document),
      nativeSmokeStatus: supportBundlePreviewNativeSmokeValue(
        document,
        'status',
      ),
      nativeSmokeSummary: supportBundlePreviewNativeSmokeSummary(document),
      nativeSmokeNextStep: supportBundlePreviewNativeSmokeValue(
        document,
        'next',
      ),
      nativeSmokeRuntimeNextStep: supportBundlePreviewNativeSmokeValue(
        document,
        'runtimeNext',
      ),
      nativeSmokeReadinessNextStep: supportBundlePreviewNativeSmokeValue(
        document,
        'readinessNext',
      ),
      nativeSmokeError: supportBundlePreviewNativeSmokeValue(document, 'error'),
    );
  }

  final String generatedAt;
  final int lines;
  final int bytes;
  final String? runtimeCapabilitiesSummary;
  final String? runtimeCapabilityNextStep;
  final String? runtimeDirectFfiCache;
  final String? modelNativeNextStep;
  final String? modelAdapterNextStep;
  final String? chatRunMode;
  final bool? chatCanRun;
  final String? chatRunBlockReason;
  final String? sttAudioBlockReason;
  final String? visionImageBlockReason;
  final String? sttAudioCacheStatus;
  final bool? sttAudioCanClean;
  final String? sttAudioCleanup;
  final bool? sttAudioCleaning;
  final String? visionImageCacheStatus;
  final bool? visionImageCanClean;
  final String? visionImageCleanup;
  final bool? visionImageCleaning;
  final String? ttsPlaybackCacheStatus;
  final bool? ttsPlaybackCanClean;
  final String? ttsPlaybackCleanup;
  final bool? ttsPlaybackCleaning;
  final String? lastNativeRunInputRecovery;
  final String? lastNativeRunTokenizer;
  final String? explicitTriageLabel;
  final String? explicitPrimaryTriageLabel;
  final List<SupportBundlePreviewActionItem> explicitActionItems;
  final String? nativeSmokeStatus;
  final String? nativeSmokeSummary;
  final String? nativeSmokeNextStep;
  final String? nativeSmokeRuntimeNextStep;
  final String? nativeSmokeReadinessNextStep;
  final String? nativeSmokeError;

  String get label {
    return 'Generated: $generatedAt | Lines: $lines | Size: ${_formatBytes(bytes)}';
  }

  SupportBundleReadinessSummary? get readinessSummary {
    return summarizeSupportBundleReadiness(
      SupportBundleReadinessInput(
        runtimeCapabilitiesSummary: runtimeCapabilitiesSummary,
        runtimeCapabilityNextStep: runtimeCapabilityNextStep,
        modelNativeNextStep: modelNativeNextStep,
        modelAdapterNextStep: modelAdapterNextStep,
        chatRunMode: chatRunMode,
        chatCanRun: chatCanRun,
        nativeSmokeStatus: nativeSmokeStatus,
        mediaCacheEntries: [
          for (final item in mediaCacheItems)
            SupportBundleReadinessMediaCacheEntry(
              canClean: item.canClean,
              cleaning: item.cleaning,
            ),
        ],
      ),
    );
  }

  String? get readinessSummaryLabel => readinessSummary?.label;

  List<SupportBundleReadinessItem> get readinessItems {
    return readinessSummary?.items ?? const <SupportBundleReadinessItem>[];
  }

  SupportBundlePreviewTriage get _triage {
    return SupportBundlePreviewTriage(
      SupportBundlePreviewTriageInput(
        runtimeCapabilitiesSummary: runtimeCapabilitiesSummary,
        runtimeCapabilityNextStep: runtimeCapabilityNextStep,
        runtimeDirectFfiCache: runtimeDirectFfiCache,
        modelNativeNextStep: modelNativeNextStep,
        modelAdapterNextStep: modelAdapterNextStep,
        chatRunMode: chatRunMode,
        chatCanRun: chatCanRun,
        chatRunBlockReason: chatRunBlockReason,
        sttAudioBlockReason: sttAudioBlockReason,
        visionImageBlockReason: visionImageBlockReason,
        mediaCacheItems: mediaCacheItems,
        lastNativeRunInputRecovery: lastNativeRunInputRecovery,
        lastNativeRunTokenizer: lastNativeRunTokenizer,
        explicitTriageLabel: explicitTriageLabel,
        explicitPrimaryTriageLabel: explicitPrimaryTriageLabel,
        explicitActionItems: explicitActionItems,
        nativeSmokeStatus: nativeSmokeStatus,
        nativeSmokeSummary: nativeSmokeSummary,
        nativeSmokeNextStep: nativeSmokeNextStep,
        nativeSmokeRuntimeNextStep: nativeSmokeRuntimeNextStep,
        nativeSmokeReadinessNextStep: nativeSmokeReadinessNextStep,
        nativeSmokeError: nativeSmokeError,
      ),
    );
  }

  int get actionCount => _triage.actionCount;

  int get statusCount => _triage.statusCount;

  int get warningCount => _triage.warningCount;

  int get noteCount => _triage.noteCount;

  String? get triageLabel {
    return _triage.triageLabel;
  }

  SupportBundlePreviewActionItem? get primaryActionItem {
    return _triage.primaryActionItem;
  }

  SupportBundlePreviewActionItem? get primaryWarningItem {
    return _triage.primaryWarningItem;
  }

  SupportBundlePreviewActionItem? get primaryTriageItem {
    return _triage.primaryTriageItem;
  }

  String? get primaryActionLabel {
    return _triage.primaryActionLabel;
  }

  String? get primaryTriageLabel {
    return _triage.primaryTriageLabel;
  }

  String? get nativeSmokeLabel {
    return _triage.nativeSmokeLabel;
  }

  String? get nativeSmokeNextStepLabel {
    return _triage.nativeSmokeNextStepLabel;
  }

  String? get nativeSmokeRuntimeNextStepLabel {
    return _triage.nativeSmokeRuntimeNextStepLabel;
  }

  String? get nativeSmokeReadinessNextStepLabel {
    return _triage.nativeSmokeReadinessNextStepLabel;
  }

  String? get nativeSmokeErrorLabel {
    return _triage.nativeSmokeErrorLabel;
  }

  String? get runtimeCapabilitiesLabel {
    return _triage.runtimeCapabilitiesLabel;
  }

  String? get runtimeCapabilityNextStepLabel {
    return _triage.runtimeCapabilityNextStepLabel;
  }

  String? get runtimeDirectFfiCacheLabel {
    return _triage.runtimeDirectFfiCacheLabel;
  }

  String? get modelNativeNextStepLabel {
    return _triage.modelNativeNextStepLabel;
  }

  String? get modelAdapterNextStepLabel {
    return _triage.modelAdapterNextStepLabel;
  }

  String? get chatRunLabel {
    return _triage.chatRunLabel;
  }

  String? get chatRunNextStepLabel {
    return _triage.chatRunNextStepLabel;
  }

  String? get sttAudioNextStepLabel {
    return _triage.sttAudioNextStepLabel;
  }

  String? get visionImageNextStepLabel {
    return _triage.visionImageNextStepLabel;
  }

  List<SupportBundlePreviewMediaCacheItem> get mediaCacheItems {
    return List.unmodifiable(
      [
        SupportBundlePreviewMediaCacheItem(
          title: sttAudioMediaCacheFields.title,
          status: sttAudioCacheStatus,
          canClean: sttAudioCanClean,
          cleanup: sttAudioCleanup,
          cleaning: sttAudioCleaning,
        ),
        SupportBundlePreviewMediaCacheItem(
          title: visionImageMediaCacheFields.title,
          status: visionImageCacheStatus,
          canClean: visionImageCanClean,
          cleanup: visionImageCleanup,
          cleaning: visionImageCleaning,
        ),
        SupportBundlePreviewMediaCacheItem(
          title: ttsPlaybackMediaCacheFields.title,
          status: ttsPlaybackCacheStatus,
          canClean: ttsPlaybackCanClean,
          cleanup: ttsPlaybackCleanup,
          cleaning: ttsPlaybackCleaning,
        ),
      ].where((item) => item.label != null),
    );
  }

  String? get sttAudioCacheLabel {
    return _triage.mediaCacheItemLabel(sttAudioMediaCacheFields.title);
  }

  String? get visionImageCacheLabel {
    return _triage.mediaCacheItemLabel(visionImageMediaCacheFields.title);
  }

  String? get ttsPlaybackCacheLabel {
    return _triage.mediaCacheItemLabel(ttsPlaybackMediaCacheFields.title);
  }

  String? get lastNativeRunInputRecoveryLabel {
    return _triage.lastNativeRunInputRecoveryLabel;
  }

  String? get lastNativeRunTokenizerNextStepLabel {
    return _triage.lastNativeRunTokenizerNextStepLabel;
  }

  String? get nativeSmokeStatusLabel {
    return _triage.nativeSmokeStatusLabel;
  }

  List<SupportBundlePreviewActionItem> get actionItems {
    return _triage.actionItems;
  }

  List<SupportBundlePreviewActionGroup> get actionGroups {
    return _triage.actionGroups;
  }
}

String _formatBytes(int bytes) {
  if (bytes < 1024) {
    return '$bytes B';
  }
  final kib = bytes / 1024;
  if (kib < 1024) {
    return '${kib.toStringAsFixed(kib < 10 ? 1 : 0)} KiB';
  }
  final mib = kib / 1024;
  return '${mib.toStringAsFixed(mib < 10 ? 1 : 0)} MiB';
}
