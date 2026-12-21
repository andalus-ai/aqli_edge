import '../models/example_models.dart';
import '../runtime/native_run_diagnostics.dart';
import 'activity_logs.dart';
import 'chat_diagnostics.dart';
import 'chat_messages.dart';
import 'diagnostic_redaction.dart';
import 'support_bundle_preview.dart';

const String supportBundleCopiedMessage = 'Redacted support bundle copied';
const String supportBundleCopyFailedMessage = 'Could not copy support bundle';
const String supportBundleSectionCopiedMessage =
    'Redacted support bundle section copied';
const String supportBundleSectionCopyFailedMessage =
    'Could not copy support bundle section';
const String supportBundleSavedMessage = 'Redacted support bundle saved';
const String supportBundleSaveCancelledMessage =
    'Support bundle save cancelled';
const String supportBundleSaveFailedMessage = 'Could not save support bundle';
const String supportBundleSectionSavedMessage =
    'Redacted support bundle section saved';
const String supportBundleSectionSaveCancelledMessage =
    'Support bundle section save cancelled';
const String supportBundleSectionSaveFailedMessage =
    'Could not save support bundle section';

String supportBundleSuggestedFileName({DateTime? generatedAt}) {
  final timestamp = _supportBundleTimestamp(generatedAt);
  return 'aqli-edge-support-$timestamp.txt';
}

String supportBundleSectionSuggestedFileName(
  String sectionTitle, {
  DateTime? generatedAt,
}) {
  final sectionSlug = _supportBundleSectionSlug(sectionTitle);
  final timestamp = _supportBundleTimestamp(generatedAt);
  return 'aqli-edge-support-$sectionSlug-$timestamp.txt';
}

String exportSupportBundle({
  required String runtimeDiagnostics,
  required String modelDiagnostics,
  String nativeSmokeDiagnostics = '',
  String mediaCacheDiagnostics = '',
  String chatDiagnostics = '',
  List<LogEntry> logs = const [],
  List<ChatMessage> messages = const [],
  NativeRunDiagnostics? runDiagnostics,
  DateTime? generatedAt,
  int maxLogEntries = 80,
  bool redactSecrets = true,
}) {
  final includedLogs = _lastEntries(logs, maxLogEntries);
  final metadataLines = [
    'Aqli Edge support bundle',
    'generatedAt: ${(generatedAt ?? DateTime.now()).toIso8601String()}',
    'redacted: $redactSecrets',
  ];
  final detailLines = [
    '',
    '## Runtime',
    _sectionBody(runtimeDiagnostics),
    '',
    '## Native smoke',
    _sectionBody(nativeSmokeDiagnostics),
    '',
    '## Model',
    _sectionBody(modelDiagnostics),
    '',
    '## Media cache diagnostics',
    _sectionBody(mediaCacheDiagnostics),
    '',
    '## Chat diagnostics',
    _sectionBody(chatDiagnostics),
    '',
    '## Last native run',
    nativeRunDiagnosticsExportText(runDiagnostics),
    '',
    '## Chat',
    messages.isEmpty ? 'none' : exportChatMessages(messages),
    '',
    '## Activity log',
    logs.isEmpty
        ? 'none'
        : 'showing ${includedLogs.length} of ${logs.length} entries',
    if (includedLogs.isNotEmpty) exportActivityLogEntries(includedLogs),
  ];
  final previewText = [...metadataLines, ...detailLines].join('\n');
  final bundle = [
    ...metadataLines,
    '',
    '## Triage',
    _triageSectionBody(previewText),
    ...detailLines,
  ].join('\n');
  return redactSecrets ? redactDiagnosticText(bundle) : bundle;
}

String _triageSectionBody(String bundleText) {
  final summary = SupportBundlePreviewSummary.fromText(bundleText);
  final triage = summary.triageLabel;
  if (triage == null) {
    return 'summary: No triage signals\n'
        'first: none\n'
        'counts: actions=0 warnings=0 status=0 notes=0';
  }
  return [
    'summary: $triage',
    'first: ${summary.primaryTriageLabel ?? 'none'}',
    'counts: actions=${summary.actionCount} warnings=${summary.warningCount} '
        'status=${summary.statusCount} notes=${summary.noteCount}',
    ..._triageGroupDetailLines(summary),
  ].join('\n');
}

Iterable<String> _triageGroupDetailLines(
  SupportBundlePreviewSummary summary,
) sync* {
  for (final group in summary.actionGroups) {
    final key = _triageGroupKey(group.tone);
    yield '$key: ${group.countLabel}';
    var index = 1;
    for (final item in group.items) {
      yield '$key[$index]: ${item.label}';
      index += 1;
    }
  }
}

String _triageGroupKey(SupportBundlePreviewActionTone tone) {
  return switch (tone) {
    SupportBundlePreviewActionTone.action => 'actions',
    SupportBundlePreviewActionTone.warning => 'warnings',
    SupportBundlePreviewActionTone.status => 'status',
    SupportBundlePreviewActionTone.neutral => 'notes',
  };
}

List<LogEntry> _lastEntries(List<LogEntry> entries, int maxEntries) {
  if (maxEntries <= 0 || entries.isEmpty) {
    return const [];
  }
  if (entries.length <= maxEntries) {
    return entries;
  }
  return entries.sublist(entries.length - maxEntries);
}

String _sectionBody(String value) {
  final trimmed = value.trim();
  return trimmed.isEmpty ? 'none' : trimmed;
}

String _supportBundleTimestamp(DateTime? generatedAt) {
  return (generatedAt ?? DateTime.now())
      .toUtc()
      .toIso8601String()
      .replaceAll(':', '')
      .replaceAll('.', '-');
}

String _supportBundleSectionSlug(String sectionTitle) {
  final slug = sectionTitle
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return slug.isEmpty ? 'section' : slug;
}
