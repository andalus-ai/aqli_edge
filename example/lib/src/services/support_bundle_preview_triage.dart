import 'support_bundle_preview_actions.dart';
import 'support_bundle_preview_triage_actions.dart';
import 'support_bundle_preview_triage_input.dart';
import 'support_bundle_preview_triage_labels.dart';

export 'support_bundle_preview_triage_actions.dart';
export 'support_bundle_preview_triage_input.dart';
export 'support_bundle_preview_triage_labels.dart';

/// Coordinates support bundle preview labels and grouped triage actions.
class SupportBundlePreviewTriage {
  SupportBundlePreviewTriage(this.input);

  final SupportBundlePreviewTriageInput input;

  late final SupportBundlePreviewTriageLabels labels =
      SupportBundlePreviewTriageLabels(input);

  late final SupportBundlePreviewTriageActions actions =
      SupportBundlePreviewTriageActions(input: input, labels: labels);

  int get actionCount {
    return actions.actionItemCount(SupportBundlePreviewActionTone.action);
  }

  int get statusCount {
    return actions.actionItemCount(SupportBundlePreviewActionTone.status);
  }

  int get warningCount {
    return actions.actionItemCount(SupportBundlePreviewActionTone.warning);
  }

  int get noteCount {
    return actions.actionItemCount(SupportBundlePreviewActionTone.neutral);
  }

  String? get triageLabel {
    final computedItems = actions.computedActionItems;
    if (computedItems.isEmpty && input.explicitTriageLabel != null) {
      return input.explicitTriageLabel;
    }
    if (actionItems.isEmpty) {
      return null;
    }

    final parts = <String>[
      actionCount == 0
          ? 'No actions need attention'
          : actionCount == 1
          ? '1 action needs attention'
          : '$actionCount actions need attention',
      if (warningCount > 0) _countLabel(warningCount, 'warning'),
      if (statusCount > 0) _countLabel(statusCount, 'status item'),
      if (noteCount > 0) _countLabel(noteCount, 'note'),
    ];
    return 'Triage: ${parts.join(' | ')}';
  }

  SupportBundlePreviewActionItem? get primaryActionItem {
    return actions.primaryActionItem;
  }

  SupportBundlePreviewActionItem? get primaryWarningItem {
    return actions.primaryWarningItem;
  }

  SupportBundlePreviewActionItem? get primaryTriageItem {
    return actions.primaryTriageItem;
  }

  String? get primaryActionLabel {
    final action = primaryActionItem;
    if (action == null) {
      return null;
    }
    return 'Start with: ${action.label}';
  }

  String? get primaryTriageLabel {
    final item = primaryTriageItem;
    if (item == null) {
      return input.explicitPrimaryTriageLabel;
    }
    final prefix = item.tone == SupportBundlePreviewActionTone.warning
        ? 'Review first'
        : 'Start with';
    return '$prefix: ${item.label}';
  }

  String? get nativeSmokeLabel {
    return labels.nativeSmokeLabel;
  }

  String? get nativeSmokeNextStepLabel {
    return labels.nativeSmokeNextStepLabel;
  }

  String? get nativeSmokeRuntimeNextStepLabel {
    return labels.nativeSmokeRuntimeNextStepLabel;
  }

  String? get nativeSmokeReadinessNextStepLabel {
    return labels.nativeSmokeReadinessNextStepLabel;
  }

  String? get nativeSmokeErrorLabel {
    return labels.nativeSmokeErrorLabel;
  }

  String? get runtimeCapabilitiesLabel {
    return labels.runtimeCapabilitiesLabel;
  }

  String? get runtimeCapabilityNextStepLabel {
    return labels.runtimeCapabilityNextStepLabel;
  }

  String? get runtimeDirectFfiCacheLabel {
    return labels.runtimeDirectFfiCacheLabel;
  }

  String? get modelNativeNextStepLabel {
    return labels.modelNativeNextStepLabel;
  }

  String? get modelAdapterNextStepLabel {
    return labels.modelAdapterNextStepLabel;
  }

  String? get chatRunLabel {
    return labels.chatRunLabel;
  }

  String? get chatRunNextStepLabel {
    return labels.chatRunNextStepLabel;
  }

  String? get sttAudioNextStepLabel {
    return labels.sttAudioNextStepLabel;
  }

  String? get visionImageNextStepLabel {
    return labels.visionImageNextStepLabel;
  }

  String? get lastNativeRunInputRecoveryLabel {
    return labels.lastNativeRunInputRecoveryLabel;
  }

  String? get lastNativeRunTokenizerNextStepLabel {
    return labels.lastNativeRunTokenizerNextStepLabel;
  }

  String? get nativeSmokeStatusLabel {
    return labels.nativeSmokeStatusLabel;
  }

  List<SupportBundlePreviewActionItem> get actionItems {
    return actions.actionItems;
  }

  List<SupportBundlePreviewActionGroup> get actionGroups {
    return actions.actionGroups;
  }

  String? mediaCacheItemLabel(String title) {
    return labels.mediaCacheItemLabel(title);
  }
}

String _countLabel(int count, String singular) {
  return count == 1 ? '1 $singular' : '$count ${singular}s';
}
