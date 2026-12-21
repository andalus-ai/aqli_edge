import 'package:flutter/material.dart';

import '../models/example_models.dart';
import 'chat_bubble.dart';

class ChatTranscript extends StatelessWidget {
  const ChatTranscript({
    required this.messages,
    required this.scrollController,
    super.key,
  });

  final List<ChatMessage> messages;
  final ScrollController scrollController;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 320,
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: messages.isEmpty
          ? const Center(child: Text('No messages yet'))
          : ListView.builder(
              controller: scrollController,
              padding: const EdgeInsets.all(12),
              itemCount: messages.length,
              itemBuilder: (context, index) {
                final message = messages[index];
                return ChatBubble(
                  role: message.role,
                  text: message.text,
                  createdAt: message.createdAt,
                );
              },
            ),
    );
  }
}
