import 'support_bundle_preview_actions.dart';
import 'support_bundle_preview_media_cache.dart';

/// Input signals used to compute support bundle preview triage labels and actions.
class SupportBundlePreviewTriageInput {
  const SupportBundlePreviewTriageInput({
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
    this.mediaCacheItems = const [],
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
  final List<SupportBundlePreviewMediaCacheItem> mediaCacheItems;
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
}
