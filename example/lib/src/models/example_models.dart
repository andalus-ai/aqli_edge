enum ModelSource {
  local('Local'),
  huggingFace('Hugging Face'),
  kaggle('Kaggle');

  const ModelSource(this.label);

  final String label;

  bool get isRemote => this != local;
}

enum RunMode {
  text('Text'),
  tts('TTS'),
  stt('STT'),
  vision('Vision');

  const RunMode(this.label);

  final String label;
}

enum TtsOutputMode {
  play('Play'),
  save('Save');

  const TtsOutputMode(this.label);

  final String label;
}

class ChatMessage {
  const ChatMessage({
    required this.role,
    required this.text,
    required this.createdAt,
  });

  final String role;
  final String text;
  final DateTime createdAt;
}

class LogEntry {
  const LogEntry({required this.time, required this.message});

  final DateTime time;
  final String message;
}
