import 'dart:io';

import 'import_path_helpers.dart';

class MediaImportCacheCleanupResult {
  const MediaImportCacheCleanupResult({
    required this.totalEntries,
    required this.keptEntries,
    required this.removedEntries,
    required this.removedBytes,
  });

  final int totalEntries;
  final int keptEntries;
  final int removedEntries;
  final int removedBytes;

  bool get removedAny => removedEntries > 0;
}

class MediaImportCacheSummary {
  const MediaImportCacheSummary({
    required this.totalEntries,
    required this.activeEntries,
    required this.oldEntries,
    required this.totalBytes,
    required this.oldBytes,
  });

  final int totalEntries;
  final int activeEntries;
  final int oldEntries;
  final int totalBytes;
  final int oldBytes;

  bool get isEmpty => totalEntries == 0;
  bool get hasOldEntries => oldEntries > 0;
}

class _MediaImportCacheEntry {
  const _MediaImportCacheEntry({
    required this.entity,
    required this.modified,
    required this.bytes,
    required this.preserve,
  });

  final FileSystemEntity entity;
  final DateTime modified;
  final int bytes;
  final bool preserve;
}

Future<MediaImportCacheCleanupResult> pruneMediaImportCache({
  required Directory importRoot,
  required int maxEntries,
  String? preservePath,
}) async {
  if (maxEntries < 1 || !await importRoot.exists()) {
    return const MediaImportCacheCleanupResult(
      totalEntries: 0,
      keptEntries: 0,
      removedEntries: 0,
      removedBytes: 0,
    );
  }

  final entries = await _listMediaImportCacheEntries(
    importRoot: importRoot,
    preservePath: preservePath,
  );
  if (entries.length <= maxEntries) {
    return MediaImportCacheCleanupResult(
      totalEntries: entries.length,
      keptEntries: entries.length,
      removedEntries: 0,
      removedBytes: 0,
    );
  }

  final sorted = _sortMediaImportCacheEntries(entries);
  final keep = sorted
      .take(maxEntries)
      .map((entry) => entry.entity.path)
      .toSet();
  var removedEntries = 0;
  var removedBytes = 0;
  for (final entry in sorted.skip(maxEntries)) {
    if (keep.contains(entry.entity.path)) {
      continue;
    }
    await entry.entity.delete(recursive: true);
    removedEntries += 1;
    removedBytes += entry.bytes;
  }

  return MediaImportCacheCleanupResult(
    totalEntries: entries.length,
    keptEntries: keep.length,
    removedEntries: removedEntries,
    removedBytes: removedBytes,
  );
}

Future<MediaImportCacheSummary> inspectMediaImportCache({
  required Directory importRoot,
  required int maxEntries,
  String? preservePath,
}) async {
  if (maxEntries < 1 || !await importRoot.exists()) {
    return const MediaImportCacheSummary(
      totalEntries: 0,
      activeEntries: 0,
      oldEntries: 0,
      totalBytes: 0,
      oldBytes: 0,
    );
  }

  final entries = await _listMediaImportCacheEntries(
    importRoot: importRoot,
    preservePath: preservePath,
  );
  final sorted = _sortMediaImportCacheEntries(entries);
  final active = sorted.take(maxEntries).toList();
  final old = sorted.skip(maxEntries).toList();
  return MediaImportCacheSummary(
    totalEntries: entries.length,
    activeEntries: active.length,
    oldEntries: old.length,
    totalBytes: entries.fold(0, (total, entry) => total + entry.bytes),
    oldBytes: old.fold(0, (total, entry) => total + entry.bytes),
  );
}

List<_MediaImportCacheEntry> _sortMediaImportCacheEntries(
  List<_MediaImportCacheEntry> entries,
) {
  return [...entries]..sort((left, right) {
    if (left.preserve != right.preserve) {
      return left.preserve ? -1 : 1;
    }
    return right.modified.compareTo(left.modified);
  });
}

Future<List<_MediaImportCacheEntry>> _listMediaImportCacheEntries({
  required Directory importRoot,
  String? preservePath,
}) async {
  final entries = <_MediaImportCacheEntry>[];
  await for (final entity in importRoot.list(followLinks: false)) {
    entries.add(await _mediaImportCacheEntry(entity, preservePath));
  }
  return entries;
}

Future<_MediaImportCacheEntry> _mediaImportCacheEntry(
  FileSystemEntity entity,
  String? preservePath,
) async {
  final detail = await _mediaImportCacheEntityDetail(entity);
  return _MediaImportCacheEntry(
    entity: entity,
    modified: detail.modified,
    bytes: detail.bytes,
    preserve: isPathInsideDirectory(
      path: preservePath ?? '',
      directoryPath: entity.path,
    ),
  );
}

Future<({int bytes, DateTime modified})> _mediaImportCacheEntityDetail(
  FileSystemEntity entity,
) async {
  final stat = await entity.stat();
  if (stat.type != FileSystemEntityType.directory) {
    return (bytes: stat.size, modified: stat.modified);
  }

  var bytes = 0;
  DateTime? modified;
  await for (final child in Directory(
    entity.path,
  ).list(recursive: true, followLinks: false)) {
    final childStat = await child.stat();
    bytes += childStat.size;
    if (modified == null || childStat.modified.isAfter(modified)) {
      modified = childStat.modified;
    }
  }
  return (bytes: bytes, modified: modified ?? stat.modified);
}
