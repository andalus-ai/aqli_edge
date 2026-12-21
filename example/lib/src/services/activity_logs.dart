import '../models/example_models.dart';
import 'diagnostic_redaction.dart';

const int defaultMaxActivityLogEntries = 120;
const String defaultActivityLogExportSource = 'aqli_edge_example';
const String activityLogClearedMessage = 'Activity log cleared';
const String activityLogCopyFailedMessage = 'Could not copy activity log';

List<LogEntry> appendActivityLogEntry(
  List<LogEntry> entries,
  String message, {
  DateTime? time,
  int maxEntries = defaultMaxActivityLogEntries,
}) {
  final next = [
    ...entries,
    LogEntry(time: time ?? DateTime.now(), message: message),
  ];
  if (maxEntries <= 0) {
    return const [];
  }
  if (next.length <= maxEntries) {
    return next;
  }
  return next.sublist(next.length - maxEntries);
}

String exportActivityLogEntries(
  Iterable<LogEntry> entries, {
  String source = defaultActivityLogExportSource,
  bool redactSecrets = false,
}) {
  final exportText = entries
      .map((entry) => formatActivityLogEntryForExport(entry, source: source))
      .join('\n');
  return redactSecrets ? redactDiagnosticText(exportText) : exportText;
}

String formatActivityLogEntryForExport(
  LogEntry entry, {
  String source = defaultActivityLogExportSource,
}) {
  final normalizedSource = source.trim();
  final sourcePrefix = normalizedSource.isEmpty ? '' : ' [$normalizedSource]';
  return '${entry.time.toIso8601String()}$sourcePrefix  ${entry.message}';
}

String activityLogCopiedMessage(int count, {bool redacted = false}) {
  final redactedPrefix = redacted ? 'redacted ' : '';
  if (count == 1) {
    return 'Copied 1 ${redactedPrefix}log entry';
  }
  return 'Copied $count ${redactedPrefix}log entries';
}
