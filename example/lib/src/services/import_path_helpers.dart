import 'package:path/path.dart' as p;

String safeImportDirectoryName(
  String sourcePath, {
  required String fallbackName,
  bool includeStableHash = false,
}) {
  final stem = p.basenameWithoutExtension(sourcePath).trim();
  final safe = safeImportPathSegment(stem);
  final base = safe.isEmpty ? fallbackName : safe;
  if (!includeStableHash) {
    return base;
  }
  final separator = base.endsWith('_') || base.endsWith('-') ? '' : '_';
  return '$base$separator${stableImportPathHash(sourcePath)}';
}

String safeImportFilename(String sourcePath, {required String fallbackName}) {
  final basename = p.basename(sourcePath).trim();
  final safe = safeImportPathSegment(basename);
  if (safe.isNotEmpty) {
    return safe;
  }
  final extension = p.extension(sourcePath);
  return extension.isEmpty ? fallbackName : '$fallbackName$extension';
}

String safeImportPathSegment(String value) {
  return value.trim().replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_');
}

bool isPathInsideDirectory({
  required String path,
  required String? directoryPath,
}) {
  final directory = directoryPath?.trim() ?? '';
  if (directory.isEmpty) {
    return false;
  }
  final normalizedDirectory = p.normalize(directory);
  final normalizedPath = p.normalize(path);
  return p.equals(normalizedDirectory, normalizedPath) ||
      p.isWithin(normalizedDirectory, normalizedPath);
}

String stableImportPathHash(String path) {
  var hash = 0x811c9dc5;
  for (final codeUnit in p.normalize(path).codeUnits) {
    hash ^= codeUnit;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}
