import 'package:flutter/material.dart';

List<Widget> buildChatSectionActions({
  required bool hasMessages,
  required VoidCallback onCopyChatDiagnostics,
  required VoidCallback onCopyChat,
  required VoidCallback onClearChat,
}) {
  return [
    IconButton(
      tooltip: 'Copy redacted chat diagnostics',
      icon: const Icon(Icons.fact_check_outlined),
      onPressed: onCopyChatDiagnostics,
    ),
    IconButton(
      tooltip: 'Copy redacted chat',
      icon: const Icon(Icons.copy_all),
      onPressed: hasMessages ? onCopyChat : null,
    ),
    IconButton(
      tooltip: 'Clear chat',
      icon: const Icon(Icons.playlist_remove),
      onPressed: hasMessages ? onClearChat : null,
    ),
  ];
}
