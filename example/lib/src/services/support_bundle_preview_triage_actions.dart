import 'support_bundle_preview_actions.dart';
import 'support_bundle_preview_triage_input.dart';
import 'support_bundle_preview_triage_labels.dart';
import 'support_bundle_readiness.dart';

/// Resolves support bundle preview labels into grouped actions, warnings, and notes.
class SupportBundlePreviewTriageActions {
  SupportBundlePreviewTriageActions({
    required this.input,
    required this.labels,
  });

  final SupportBundlePreviewTriageInput input;
  final SupportBundlePreviewTriageLabels labels;

  SupportBundlePreviewActionItem? get primaryActionItem {
    return preferredItem(SupportBundlePreviewActionTone.action);
  }

  SupportBundlePreviewActionItem? get primaryWarningItem {
    return preferredItem(SupportBundlePreviewActionTone.warning);
  }

  SupportBundlePreviewActionItem? get primaryTriageItem {
    return primaryActionItem ?? primaryWarningItem;
  }

  late final List<SupportBundlePreviewActionItem> actionItems =
      _resolveActionItems();

  late final List<SupportBundlePreviewActionGroup> actionGroups =
      _buildActionGroups();

  late final List<SupportBundlePreviewActionItem> computedActionItems =
      _computeActionItems();

  List<SupportBundlePreviewActionItem> _resolveActionItems() {
    final items = computedActionItems;
    if (items.isNotEmpty) {
      return items;
    }
    return List.unmodifiable(input.explicitActionItems);
  }

  List<SupportBundlePreviewActionGroup> _buildActionGroups() {
    final items = actionItems;
    return List.unmodifiable(
      [
        _actionGroup(
          title: 'Next actions',
          tone: SupportBundlePreviewActionTone.action,
          items: items,
        ),
        _actionGroup(
          title: 'Warnings',
          tone: SupportBundlePreviewActionTone.warning,
          items: items,
        ),
        _actionGroup(
          title: 'Status',
          tone: SupportBundlePreviewActionTone.status,
          items: items,
        ),
        _actionGroup(
          title: 'Notes',
          tone: SupportBundlePreviewActionTone.neutral,
          items: items,
        ),
      ].where((group) => group.items.isNotEmpty),
    );
  }

  List<SupportBundlePreviewActionItem> _computeActionItems() {
    final items = <SupportBundlePreviewActionItem>[];

    void add(
      String? label,
      SupportBundlePreviewActionTone tone, {
      bool primaryCandidate = true,
    }) {
      final text = label?.trim();
      if (text == null || text.isEmpty) {
        return;
      }
      items.add(
        SupportBundlePreviewActionItem(
          label: text,
          tone: tone,
          primaryCandidate: primaryCandidate,
        ),
      );
    }

    final hasSpecificNativeSmokeAction =
        labels.nativeSmokeRuntimeNextStepLabel != null ||
        labels.nativeSmokeReadinessNextStepLabel != null ||
        labels.nativeSmokeErrorLabel != null;

    add(labels.runtimeCapabilitiesLabel, _runtimeCapabilitiesTone);
    add(
      labels.runtimeCapabilityNextStepLabel,
      SupportBundlePreviewActionTone.action,
    );
    add(
      labels.runtimeDirectFfiCacheLabel,
      SupportBundlePreviewActionTone.neutral,
    );
    add(labels.modelNativeNextStepLabel, SupportBundlePreviewActionTone.action);
    add(
      labels.modelAdapterNextStepLabel,
      SupportBundlePreviewActionTone.action,
    );
    add(
      labels.chatRunLabel,
      input.chatCanRun == false
          ? SupportBundlePreviewActionTone.action
          : SupportBundlePreviewActionTone.status,
      primaryCandidate: input.chatCanRun != false,
    );
    add(labels.chatRunNextStepLabel, SupportBundlePreviewActionTone.action);
    add(labels.sttAudioNextStepLabel, SupportBundlePreviewActionTone.action);
    add(labels.visionImageNextStepLabel, SupportBundlePreviewActionTone.action);
    for (final item in input.mediaCacheItems) {
      add(item.label, SupportBundlePreviewActionTone.status);
    }
    add(
      labels.lastNativeRunInputRecoveryLabel,
      _lastNativeRunInputRecoveryTone,
      primaryCandidate: _lastNativeRunInputRecoveryNeedsAttention,
    );
    add(
      labels.lastNativeRunTokenizerNextStepLabel,
      SupportBundlePreviewActionTone.action,
    );
    add(labels.nativeSmokeStatusLabel, _nativeSmokeStatusTone);
    add(
      labels.nativeSmokeNextStepLabel,
      SupportBundlePreviewActionTone.action,
      primaryCandidate: !hasSpecificNativeSmokeAction,
    );
    add(
      labels.nativeSmokeRuntimeNextStepLabel,
      SupportBundlePreviewActionTone.action,
    );
    add(
      labels.nativeSmokeReadinessNextStepLabel,
      SupportBundlePreviewActionTone.action,
    );
    add(labels.nativeSmokeErrorLabel, SupportBundlePreviewActionTone.action);
    add(labels.nativeSmokeLabel, SupportBundlePreviewActionTone.neutral);

    return List.unmodifiable(items);
  }

  int actionItemCount(SupportBundlePreviewActionTone tone) {
    return actionItems.where((item) => item.tone == tone).length;
  }

  SupportBundlePreviewActionItem? preferredItem(
    SupportBundlePreviewActionTone tone,
  ) {
    final candidates = actionItems
        .where((item) => item.tone == tone)
        .toList(growable: false);
    if (candidates.isEmpty) {
      return null;
    }
    for (final item in candidates) {
      if (item.primaryCandidate) {
        return item;
      }
    }
    return candidates.first;
  }

  SupportBundlePreviewActionTone get _nativeSmokeStatusTone {
    return switch (input.nativeSmokeStatus?.trim().toLowerCase()) {
      'blocked' || 'needs-attention' => SupportBundlePreviewActionTone.warning,
      _ => SupportBundlePreviewActionTone.status,
    };
  }

  SupportBundlePreviewActionTone get _runtimeCapabilitiesTone {
    return hasBlockedRuntimeCapabilities(input.runtimeCapabilitiesSummary)
        ? SupportBundlePreviewActionTone.warning
        : SupportBundlePreviewActionTone.status;
  }

  SupportBundlePreviewActionTone get _lastNativeRunInputRecoveryTone {
    return _lastNativeRunInputRecoveryNeedsAttention
        ? SupportBundlePreviewActionTone.action
        : SupportBundlePreviewActionTone.status;
  }

  bool get _lastNativeRunInputRecoveryNeedsAttention {
    final normalized = input.lastNativeRunInputRecovery?.trim().toLowerCase();
    if (normalized == null || normalized.isEmpty) {
      return false;
    }
    return normalized.contains('not readable') ||
        normalized.contains('failed') ||
        normalized.contains('select');
  }
}

SupportBundlePreviewActionGroup _actionGroup({
  required String title,
  required SupportBundlePreviewActionTone tone,
  required List<SupportBundlePreviewActionItem> items,
}) {
  return SupportBundlePreviewActionGroup(
    title: title,
    tone: tone,
    items: List.unmodifiable(items.where((item) => item.tone == tone)),
  );
}
