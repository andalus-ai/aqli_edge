import 'media_cache_diagnostics.dart';
import 'support_bundle_preview_actions.dart';
import 'support_bundle_preview_document.dart';
import 'support_bundle_preview_media_cache.dart';

String? supportBundlePreviewGeneratedAt(String text) {
  for (final line in text.split('\n')) {
    final trimmed = line.trim();
    if (trimmed.startsWith('generatedAt:')) {
      final value = trimmed.substring('generatedAt:'.length).trim();
      return value.isEmpty ? null : value;
    }
  }
  return null;
}

String? supportBundlePreviewNativeSmokeSummary(
  SupportBundlePreviewDocument document,
) {
  return supportBundlePreviewNativeSmokeValue(document, 'summary');
}

String? supportBundlePreviewNativeSmokeValue(
  SupportBundlePreviewDocument document,
  String field,
) {
  return supportBundlePreviewSectionValue(
    document,
    sectionTitle: 'native smoke',
    field: field,
  );
}

String? supportBundlePreviewModelValue(
  SupportBundlePreviewDocument document,
  String field,
) {
  return supportBundlePreviewSectionValue(
    document,
    sectionTitle: 'model',
    field: field,
  );
}

String? supportBundlePreviewChatDiagnosticsValue(
  SupportBundlePreviewDocument document,
  String field,
) {
  return supportBundlePreviewSectionValue(
    document,
    sectionTitle: 'chat diagnostics',
    field: field,
  );
}

String? supportBundlePreviewMediaCacheValue(
  SupportBundlePreviewDocument document,
  String field,
) {
  return supportBundlePreviewSectionValue(
    document,
    sectionTitle: mediaCacheDiagnosticsSectionTitle,
    field: field,
  );
}

SupportBundlePreviewMediaCacheItem
supportBundlePreviewMediaCacheItemFromDiagnostics(
  SupportBundlePreviewDocument document,
  MediaCacheDiagnosticsFieldSet fields,
) {
  return SupportBundlePreviewMediaCacheItem(
    title: fields.title,
    status: supportBundlePreviewMediaCacheValue(document, fields.cacheStatus),
    canClean: supportBundlePreviewBool(
      supportBundlePreviewMediaCacheValue(document, fields.canClean),
    ),
    cleanup: supportBundlePreviewMediaCacheValue(document, fields.cleanup),
    cleaning: supportBundlePreviewBool(
      supportBundlePreviewMediaCacheValue(document, fields.cleaning),
    ),
  );
}

String? supportBundlePreviewLastNativeRunValue(
  SupportBundlePreviewDocument document,
  String field,
) {
  return supportBundlePreviewSectionValue(
    document,
    sectionTitle: 'last native run',
    field: field,
  );
}

String? supportBundlePreviewTriageValue(
  SupportBundlePreviewDocument document,
  String field,
) {
  return supportBundlePreviewSectionValue(
    document,
    sectionTitle: 'triage',
    field: field,
  );
}

List<SupportBundlePreviewActionItem> supportBundlePreviewTriageActionItems(
  SupportBundlePreviewDocument document,
) {
  final items = <SupportBundlePreviewActionItem>[];
  for (final section in document.sections) {
    if (section.title.toLowerCase() != 'triage') {
      continue;
    }
    for (final line in section.body.split('\n')) {
      final match = RegExp(
        r'^(actions|warnings|status|notes)\[\d+\]:\s*(.+)$',
      ).firstMatch(line.trim());
      if (match == null) {
        continue;
      }
      final label = match.group(2)?.trim() ?? '';
      if (label.isEmpty) {
        continue;
      }
      items.add(
        SupportBundlePreviewActionItem(
          label: label,
          tone: supportBundlePreviewTriageActionToneForKey(
            match.group(1) ?? '',
          ),
        ),
      );
    }
  }
  return List.unmodifiable(items);
}

SupportBundlePreviewActionTone supportBundlePreviewTriageActionToneForKey(
  String key,
) {
  return switch (key) {
    'actions' => SupportBundlePreviewActionTone.action,
    'warnings' => SupportBundlePreviewActionTone.warning,
    'status' => SupportBundlePreviewActionTone.status,
    'notes' => SupportBundlePreviewActionTone.neutral,
    _ => SupportBundlePreviewActionTone.neutral,
  };
}

String? supportBundlePreviewSectionValue(
  SupportBundlePreviewDocument document, {
  required String sectionTitle,
  required String field,
}) {
  final prefix = '$field:';
  final targetSectionTitle = sectionTitle.toLowerCase();
  for (final section in document.sections) {
    if (section.title.toLowerCase() != targetSectionTitle) {
      continue;
    }
    for (final line in section.body.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.startsWith(prefix)) {
        final value = trimmed.substring(prefix.length).trim();
        return value.isEmpty || value == 'none' ? null : value;
      }
    }
  }
  return null;
}

bool? supportBundlePreviewBool(String? value) {
  final normalized = value?.trim().toLowerCase();
  if (normalized == 'true') {
    return true;
  }
  if (normalized == 'false') {
    return false;
  }
  return null;
}
