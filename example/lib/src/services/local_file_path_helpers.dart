import 'dart:io';

import 'package:path/path.dart' as p;

String normalizedLocalFilePath(String? value) {
  final normalized = value?.trim() ?? '';
  if (normalized.isEmpty) {
    return '';
  }
  if (normalized.toLowerCase().startsWith('file://')) {
    try {
      return Uri.parse(normalized).toFilePath();
    } catch (_) {
      return normalized;
    }
  }
  return normalized;
}

String expandedLocalFilePath(String value, {String? homeDirectory}) {
  final normalized = normalizedLocalFilePath(value);
  if (normalized.isEmpty) {
    return '';
  }
  final home = (homeDirectory ?? Platform.environment['HOME'] ?? '').trim();
  if (home.isEmpty || home == '~') {
    return normalized;
  }
  if (normalized == '~') {
    return home;
  }
  if (normalized.startsWith('~/')) {
    return p.join(home, normalized.substring(2));
  }
  return normalized;
}
