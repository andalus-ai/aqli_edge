import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/diagnostic_redaction.dart';

class ChatBubble extends StatelessWidget {
  const ChatBubble({
    required this.role,
    required this.text,
    this.createdAt,
    super.key,
  });

  final String role;
  final String text;
  final DateTime? createdAt;

  @override
  Widget build(BuildContext context) {
    final normalizedRole = role.trim().toLowerCase();
    final isUser = normalizedRole == 'user';
    final scheme = Theme.of(context).colorScheme;
    final color = _roleColor(normalizedRole, scheme);
    final textColor = _roleTextColor(normalizedRole, scheme);
    final label = _roleLabel(role);

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(_roleIcon(normalizedRole), size: 16, color: textColor),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      label,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (createdAt != null) ...[
                    Text(
                      _formatMessageTime(createdAt!),
                      style: Theme.of(
                        context,
                      ).textTheme.labelSmall?.copyWith(color: textColor),
                    ),
                    const SizedBox(width: 8),
                  ],
                  IconButton(
                    tooltip: 'Copy redacted ${label.toLowerCase()}',
                    onPressed: text.trim().isEmpty
                        ? null
                        : () {
                            _copyText(context, label);
                          },
                    icon: const Icon(Icons.content_copy),
                    color: textColor,
                    iconSize: 18,
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 32,
                      height: 32,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              SelectableText(text, style: TextStyle(color: textColor)),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _copyText(BuildContext context, String label) async {
    await Clipboard.setData(ClipboardData(text: redactDiagnosticText(text)));
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Copied redacted $label')));
  }
}

String _formatMessageTime(DateTime value) {
  final local = value.toLocal();
  return '${_twoDigits(local.hour)}:${_twoDigits(local.minute)}:'
      '${_twoDigits(local.second)}';
}

String _twoDigits(int value) => value.toString().padLeft(2, '0');

String _roleLabel(String role) {
  final normalizedRole = role.trim().toLowerCase();
  return switch (normalizedRole) {
    'user' => 'USER',
    'assistant' => 'ASSISTANT',
    'tts' => 'TTS',
    'transcript' => 'TRANSCRIPT',
    'error' => 'ERROR',
    _ => role.trim().isEmpty ? 'MESSAGE' : role.trim().toUpperCase(),
  };
}

IconData _roleIcon(String role) {
  return switch (role) {
    'user' => Icons.person,
    'assistant' => Icons.smart_toy,
    'tts' => Icons.volume_up,
    'transcript' => Icons.notes,
    'error' => Icons.error_outline,
    _ => Icons.chat_bubble_outline,
  };
}

Color _roleColor(String role, ColorScheme scheme) {
  return switch (role) {
    'user' => scheme.primaryContainer,
    'tts' => scheme.secondaryContainer,
    'transcript' => scheme.tertiaryContainer,
    'error' => scheme.errorContainer,
    _ => scheme.surfaceContainerHighest,
  };
}

Color _roleTextColor(String role, ColorScheme scheme) {
  return switch (role) {
    'user' => scheme.onPrimaryContainer,
    'tts' => scheme.onSecondaryContainer,
    'transcript' => scheme.onTertiaryContainer,
    'error' => scheme.onErrorContainer,
    _ => scheme.onSurfaceVariant,
  };
}
