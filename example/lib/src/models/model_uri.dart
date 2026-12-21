const String memoryModelScheme = 'memory://';
const String defaultMemoryModelPath = '${memoryModelScheme}example-model';

String normalizedModelUriOrDefault(String path) {
  final normalized = path.trim();
  return normalized.isEmpty ? defaultMemoryModelPath : normalized;
}

bool isMemoryModelPath(String? path) {
  final normalized = path?.trim() ?? '';
  return normalized.isEmpty || normalized.startsWith(memoryModelScheme);
}

bool isFileBackedModelPath(String? path) {
  final normalized = path?.trim() ?? '';
  return normalized.isNotEmpty && !isMemoryModelPath(normalized);
}
