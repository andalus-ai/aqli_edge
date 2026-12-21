import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/model_file_helpers.dart';

class LocalFileCopyResult {
  const LocalFileCopyResult({
    required this.file,
    required this.bytes,
    required this.cached,
  });

  final File file;
  final int bytes;
  final bool cached;
}

bool _sourceIsClearlyNewer(FileStat sourceStat, FileStat targetStat) {
  return sourceStat.modified.difference(targetStat.modified) >
      const Duration(seconds: 1);
}

Future<LocalFileCopyResult> copyLocalFileIfNeeded(
  File source,
  File target, {
  required String label,
  void Function(String message)? onLog,
}) async {
  final normalizedSource = p.normalize(source.path);
  final normalizedTarget = p.normalize(target.path);
  if (p.equals(normalizedSource, normalizedTarget)) {
    return LocalFileCopyResult(
      file: target,
      bytes: await target.length(),
      cached: true,
    );
  }

  final sourceStat = await source.stat();
  final sourceLength = sourceStat.size;
  await target.parent.create(recursive: true);
  if (await target.exists()) {
    final targetStat = await target.stat();
    final targetLength = targetStat.size;
    if (targetLength == sourceLength &&
        !_sourceIsClearlyNewer(sourceStat, targetStat)) {
      onLog?.call(
        'Using cached imported $label: ${target.path} '
        '(${formatByteCount(targetLength)})',
      );
      return LocalFileCopyResult(
        file: target,
        bytes: targetLength,
        cached: true,
      );
    }
  }

  final partial = File('${target.path}.part');
  if (await partial.exists()) {
    await partial.delete();
  }
  try {
    final copied = await source.copy(partial.path);
    final copiedLength = await copied.length();
    if (copiedLength != sourceLength) {
      throw StateError(
        'copied ${formatByteCount(copiedLength)} of '
        '${formatByteCount(sourceLength)}',
      );
    }
    if (await target.exists()) {
      await target.delete();
    }
    final imported = await copied.rename(target.path);
    await imported.setLastModified(sourceStat.modified);
    onLog?.call(
      'Imported $label: ${target.path} (${formatByteCount(copiedLength)})',
    );
    return LocalFileCopyResult(
      file: target,
      bytes: copiedLength,
      cached: false,
    );
  } catch (_) {
    if (await partial.exists()) {
      await partial.delete();
    }
    rethrow;
  }
}
