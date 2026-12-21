import '../models/example_models.dart';
import 'diagnostic_redaction.dart';

const String chatHistoryCopyFailedMessage = 'Could not copy chat';

String chatHistoryCopiedMessage(int count, {bool redacted = false}) {
  final redactedPrefix = redacted ? 'redacted ' : '';
  return count == 1
      ? 'Copied 1 ${redactedPrefix}chat message'
      : 'Copied $count ${redactedPrefix}chat messages';
}

List<ChatMessage> appendChatMessage(
  List<ChatMessage> messages, {
  required String role,
  required String text,
  DateTime? createdAt,
}) {
  return [
    ...messages,
    ChatMessage(role: role, text: text, createdAt: createdAt ?? DateTime.now()),
  ];
}

ChatMessage chatMessage({
  required String role,
  required String text,
  DateTime? createdAt,
}) {
  return ChatMessage(
    role: role,
    text: text,
    createdAt: createdAt ?? DateTime.now(),
  );
}

String formatChatMessageForExport(ChatMessage message) {
  final timestamp = message.createdAt.toUtc().toIso8601String();
  final role = message.role.trim().isEmpty
      ? 'MESSAGE'
      : message.role.trim().toUpperCase();
  return '$timestamp  $role\n${message.text.trim()}';
}

String exportChatMessages(
  List<ChatMessage> messages, {
  bool redactSecrets = false,
}) {
  final exportText = messages.map(formatChatMessageForExport).join('\n\n');
  return redactSecrets ? redactDiagnosticText(exportText) : exportText;
}
