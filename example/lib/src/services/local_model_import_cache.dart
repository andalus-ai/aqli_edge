import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/example_models.dart';
import '../models/model_file_helpers.dart';
import '../models/model_uri.dart' as model_uri;
import 'model_library.dart';

const int localModelImportManifestSchemaVersion = 1;
const String localModelImportManifestFilename =
    'aqli_edge_local_model_import.json';
const String localModelImportRootDirectoryName = 'local_models';

class LocalModelImportMetadata {
  const LocalModelImportMetadata({
    required this.importedPath,
    required this.originalPath,
    required this.bytes,
    required this.cached,
    this.modelFormat,
    this.importedAt,
  });

  final String importedPath;
  final String originalPath;
  final int bytes;
  final bool cached;
  final String? modelFormat;
  final DateTime? importedAt;

  factory LocalModelImportMetadata.fromJson(Map<String, Object?> json) {
    final schemaVersion = json['schemaVersion'];
    if (schemaVersion is! int ||
        schemaVersion != localModelImportManifestSchemaVersion) {
      throw const FormatException('unsupported local model import manifest');
    }
    return LocalModelImportMetadata(
      importedPath: _requiredNonEmptyString(json, 'importedPath'),
      originalPath: _requiredNonEmptyString(json, 'originalPath'),
      bytes: _requiredNonNegativeInt(json, 'bytes'),
      cached: json['cached'] == true,
      modelFormat: _optionalString(json['modelFormat']),
      importedAt: _optionalDateTime(json['importedAt']),
    );
  }

  Map<String, Object?> toJson() {
    return {
      'schemaVersion': localModelImportManifestSchemaVersion,
      'importedPath': importedPath,
      'originalPath': originalPath,
      'bytes': bytes,
      'cached': cached,
      if (modelFormat != null) 'modelFormat': modelFormat,
      if (importedAt != null) 'importedAt': importedAt!.toIso8601String(),
    };
  }

  LocalModelImportMetadata copyWith({
    String? importedPath,
    String? originalPath,
    int? bytes,
    bool? cached,
    String? modelFormat,
    DateTime? importedAt,
  }) {
    return LocalModelImportMetadata(
      importedPath: importedPath ?? this.importedPath,
      originalPath: originalPath ?? this.originalPath,
      bytes: bytes ?? this.bytes,
      cached: cached ?? this.cached,
      modelFormat: modelFormat ?? this.modelFormat,
      importedAt: importedAt ?? this.importedAt,
    );
  }
}

class LocalModelImportCacheCleanupResult {
  const LocalModelImportCacheCleanupResult({
    required this.totalEntries,
    required this.preservedEntries,
    required this.skippedEntries,
    required this.removedEntries,
    required this.removedBytes,
  });

  final int totalEntries;
  final int preservedEntries;
  final int skippedEntries;
  final int removedEntries;
  final int removedBytes;

  int get keptEntries => totalEntries - removedEntries;
  bool get removedAny => removedEntries > 0;
}

class LocalModelImportCacheSummary {
  const LocalModelImportCacheSummary({
    required this.totalEntries,
    required this.activeEntries,
    required this.orphanedEntries,
    required this.skippedEntries,
    required this.totalBytes,
    required this.orphanedBytes,
  });

  final int totalEntries;
  final int activeEntries;
  final int orphanedEntries;
  final int skippedEntries;
  final int totalBytes;
  final int orphanedBytes;

  bool get isEmpty => totalEntries == 0;
  bool get hasOrphans => orphanedEntries > 0;
}

File localModelImportManifestFile(File importedModel) {
  return File(
    p.join(importedModel.parent.path, localModelImportManifestFilename),
  );
}

Directory localModelImportRootDirectory(Directory applicationSupportDirectory) {
  return Directory(
    p.join(
      applicationSupportDirectory.path,
      'aqli_edge',
      localModelImportRootDirectoryName,
    ),
  );
}

Future<File> writeLocalModelImportManifest({
  required File importedModel,
  required LocalModelImportMetadata metadata,
  DateTime? importedAt,
  void Function(String message)? onLog,
}) async {
  final file = localModelImportManifestFile(importedModel);
  final manifestMetadata = metadata.copyWith(
    importedPath: importedModel.path,
    importedAt: importedAt ?? metadata.importedAt ?? DateTime.now().toUtc(),
  );
  const encoder = JsonEncoder.withIndent('  ');
  await file.parent.create(recursive: true);
  final tmp = File('${file.path}.tmp');
  await tmp.writeAsString(
    '${encoder.convert(manifestMetadata.toJson())}\n',
    flush: true,
  );
  await tmp.rename(file.path);
  onLog?.call('Local model import manifest written: ${file.path}');
  return file;
}

Future<LocalModelImportMetadata?> readLocalModelImportManifest(
  File importedModel,
) async {
  final file = localModelImportManifestFile(importedModel);
  final metadata = await _readLocalModelImportManifestFile(file);
  return metadata?.copyWith(importedPath: importedModel.path);
}

Future<LocalModelImportCacheCleanupResult> pruneLocalModelImportCache({
  required Directory importRoot,
  Iterable<String> preservePaths = const <String>[],
  void Function(String message)? onLog,
}) async {
  if (!await _safeDirectoryExists(importRoot)) {
    return const LocalModelImportCacheCleanupResult(
      totalEntries: 0,
      preservedEntries: 0,
      skippedEntries: 0,
      removedEntries: 0,
      removedBytes: 0,
    );
  }

  final normalizedPreservePaths = _normalizedPathSet(preservePaths);
  var totalEntries = 0;
  var preservedEntries = 0;
  var skippedEntries = 0;
  var removedEntries = 0;
  var removedBytes = 0;

  await for (final entity in importRoot.list(followLinks: false)) {
    totalEntries += 1;
    final entry = await _localModelImportCacheEntry(
      entity,
      normalizedPreservePaths,
    );
    switch (entry.disposition) {
      case _LocalModelImportCacheEntryDisposition.active:
        preservedEntries += 1;
        break;
      case _LocalModelImportCacheEntryDisposition.skipped:
        skippedEntries += 1;
        break;
      case _LocalModelImportCacheEntryDisposition.orphaned:
        await entry.entity.delete(recursive: true);
        removedEntries += 1;
        removedBytes += entry.bytes;
        break;
    }
  }

  final result = LocalModelImportCacheCleanupResult(
    totalEntries: totalEntries,
    preservedEntries: preservedEntries,
    skippedEntries: skippedEntries,
    removedEntries: removedEntries,
    removedBytes: removedBytes,
  );
  if (result.removedAny) {
    onLog?.call(localModelImportCacheCleanupLogLine(result));
  }
  return result;
}

Future<LocalModelImportCacheSummary> inspectLocalModelImportCache({
  required Directory importRoot,
  Iterable<String> preservePaths = const <String>[],
}) async {
  if (!await _safeDirectoryExists(importRoot)) {
    return const LocalModelImportCacheSummary(
      totalEntries: 0,
      activeEntries: 0,
      orphanedEntries: 0,
      skippedEntries: 0,
      totalBytes: 0,
      orphanedBytes: 0,
    );
  }

  final normalizedPreservePaths = _normalizedPathSet(preservePaths);
  var totalEntries = 0;
  var activeEntries = 0;
  var orphanedEntries = 0;
  var skippedEntries = 0;
  var totalBytes = 0;
  var orphanedBytes = 0;

  await for (final entity in importRoot.list(followLinks: false)) {
    totalEntries += 1;
    final entry = await _localModelImportCacheEntry(
      entity,
      normalizedPreservePaths,
    );
    totalBytes += entry.bytes;
    switch (entry.disposition) {
      case _LocalModelImportCacheEntryDisposition.active:
        activeEntries += 1;
        break;
      case _LocalModelImportCacheEntryDisposition.skipped:
        skippedEntries += 1;
        break;
      case _LocalModelImportCacheEntryDisposition.orphaned:
        orphanedEntries += 1;
        orphanedBytes += entry.bytes;
        break;
    }
  }

  return LocalModelImportCacheSummary(
    totalEntries: totalEntries,
    activeEntries: activeEntries,
    orphanedEntries: orphanedEntries,
    skippedEntries: skippedEntries,
    totalBytes: totalBytes,
    orphanedBytes: orphanedBytes,
  );
}

String localModelImportCacheCleanupLogLine(
  LocalModelImportCacheCleanupResult result,
) {
  if (!result.removedAny) {
    return 'Local model import cleanup: no orphaned imports found';
  }
  return 'Local model import cleanup removed ${result.removedEntries} '
      'orphaned ${result.removedEntries == 1 ? 'import' : 'imports'} '
      '(${formatByteCount(result.removedBytes)})';
}

String localModelImportCacheSummaryStatus(
  LocalModelImportCacheSummary summary,
) {
  if (summary.isEmpty) {
    return 'Local import cache: empty';
  }
  final parts = <String>[
    '${summary.activeEntries} active',
    '${summary.orphanedEntries} orphaned',
    if (summary.skippedEntries > 0) '${summary.skippedEntries} skipped',
  ];
  return 'Local import cache: ${parts.join(', ')} '
      '(${formatByteCount(summary.totalBytes)})';
}

bool canCleanLocalModelImports(LocalModelImportCacheSummary? summary) {
  return summary == null || summary.hasOrphans;
}

String localModelImportCleanupTooltip(LocalModelImportCacheSummary? summary) {
  if (summary == null) {
    return 'Clean orphaned sandbox model imports';
  }
  if (!summary.hasOrphans) {
    return 'No orphaned sandbox model imports';
  }
  final imports = summary.orphanedEntries == 1 ? 'import' : 'imports';
  return 'Clean ${summary.orphanedEntries} orphaned sandbox model $imports '
      '(${formatByteCount(summary.orphanedBytes)})';
}

String localModelImportRootUnavailableLogLine(Object error) {
  return 'Local model import root unavailable: $error';
}

String? selectedLocalModelImportDetails({
  required ModelLibraryEntry? selectedEntry,
  required LocalModelImportMetadata? metadata,
}) {
  final savedDetails = modelLibraryEntryImportDetails(selectedEntry);
  if (savedDetails != null) {
    return savedDetails;
  }
  if (metadata == null) {
    return null;
  }
  final parts = <String>[
    'from ${p.basename(metadata.originalPath)}',
    formatByteCount(metadata.bytes),
  ];
  if (metadata.cached) {
    parts.add('cached');
  }
  return 'Imported ${parts.join(', ')}';
}

Set<String> preservedLocalModelImportPaths({
  required String? selectedModelPath,
  required String? typedModelPath,
  required Iterable<ModelLibraryEntry> savedModels,
}) {
  final paths = <String>{};

  void addPath(String? value) {
    final normalized = value?.trim() ?? '';
    if (model_uri.isFileBackedModelPath(normalized)) {
      paths.add(p.normalize(normalized));
    }
  }

  addPath(selectedModelPath);
  addPath(typedModelPath);
  for (final entry in savedModels) {
    if (entry.source == ModelSource.local) {
      addPath(entry.modelPath);
    }
  }
  return paths;
}

enum _LocalModelImportCacheEntryDisposition { active, orphaned, skipped }

class _LocalModelImportCacheEntry {
  const _LocalModelImportCacheEntry({
    required this.entity,
    required this.disposition,
    required this.bytes,
  });

  final FileSystemEntity entity;
  final _LocalModelImportCacheEntryDisposition disposition;
  final int bytes;
}

Future<LocalModelImportMetadata?> _readLocalModelImportManifestFile(
  File file,
) async {
  if (!await file.exists()) {
    return null;
  }
  try {
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! Map) {
      return null;
    }
    return LocalModelImportMetadata.fromJson(
      Map<String, Object?>.from(decoded),
    );
  } on FormatException {
    return null;
  } on FileSystemException {
    return null;
  }
}

Future<_LocalModelImportCacheEntry> _localModelImportCacheEntry(
  FileSystemEntity entity,
  Set<String> normalizedPreservePaths,
) async {
  final detail = await _localModelImportCacheEntityDetail(entity);
  final stat = await entity.stat();
  if (stat.type != FileSystemEntityType.directory) {
    return _LocalModelImportCacheEntry(
      entity: entity,
      disposition: _LocalModelImportCacheEntryDisposition.skipped,
      bytes: detail.bytes,
    );
  }

  final entryDirectory = Directory(entity.path);
  final normalizedEntryDirectory = p.normalize(entryDirectory.path);
  final manifest = File(
    p.join(entryDirectory.path, localModelImportManifestFilename),
  );
  if (!await _safeFileExists(manifest)) {
    return _LocalModelImportCacheEntry(
      entity: entity,
      disposition: _LocalModelImportCacheEntryDisposition.skipped,
      bytes: detail.bytes,
    );
  }

  if (_anyPathInDirectory(normalizedPreservePaths, normalizedEntryDirectory)) {
    return _LocalModelImportCacheEntry(
      entity: entity,
      disposition: _LocalModelImportCacheEntryDisposition.active,
      bytes: detail.bytes,
    );
  }

  final metadata = await _readLocalModelImportManifestFile(manifest);
  final disposition =
      metadata != null &&
          _pathIsInDirectory(
            path: metadata.importedPath,
            directoryPath: normalizedEntryDirectory,
          )
      ? _LocalModelImportCacheEntryDisposition.orphaned
      : _LocalModelImportCacheEntryDisposition.skipped;
  return _LocalModelImportCacheEntry(
    entity: entity,
    disposition: disposition,
    bytes: detail.bytes,
  );
}

Future<({int bytes, DateTime modified})> _localModelImportCacheEntityDetail(
  FileSystemEntity entity,
) async {
  final stat = await entity.stat();
  if (stat.type != FileSystemEntityType.directory) {
    return (bytes: stat.size, modified: stat.modified);
  }

  var bytes = 0;
  var modified = stat.modified;
  await for (final child in Directory(
    entity.path,
  ).list(recursive: true, followLinks: false)) {
    final childStat = await child.stat();
    bytes += childStat.size;
    if (childStat.modified.isAfter(modified)) {
      modified = childStat.modified;
    }
  }
  return (bytes: bytes, modified: modified);
}

Future<bool> _safeFileExists(File file) async {
  try {
    return await file.exists();
  } on FileSystemException {
    return false;
  }
}

Future<bool> _safeDirectoryExists(Directory directory) async {
  try {
    return await directory.exists();
  } on FileSystemException {
    return false;
  }
}

Set<String> _normalizedPathSet(Iterable<String> paths) {
  final normalized = <String>{};
  for (final path in paths) {
    final trimmed = path.trim();
    if (trimmed.isNotEmpty) {
      normalized.add(p.normalize(trimmed));
    }
  }
  return normalized;
}

bool _anyPathInDirectory(Set<String> paths, String directoryPath) {
  for (final path in paths) {
    if (_pathIsInDirectory(path: path, directoryPath: directoryPath)) {
      return true;
    }
  }
  return false;
}

bool _pathIsInDirectory({required String path, required String directoryPath}) {
  final normalizedDirectory = p.normalize(directoryPath);
  final normalizedPath = p.normalize(path);
  return p.equals(normalizedDirectory, normalizedPath) ||
      p.isWithin(normalizedDirectory, normalizedPath);
}

String _requiredNonEmptyString(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! String || value.trim().isEmpty) {
    throw FormatException('local model import field "$key" is required');
  }
  return value.trim();
}

String? _optionalString(Object? value) {
  if (value == null) {
    return null;
  }
  final normalized = value.toString().trim();
  return normalized.isEmpty ? null : normalized;
}

int _requiredNonNegativeInt(Map<String, Object?> json, String key) {
  final value = json[key];
  final parsed = switch (value) {
    int() => value,
    num() => value.toInt(),
    String() => int.tryParse(value.trim()),
    _ => null,
  };
  if (parsed == null || parsed < 0) {
    throw FormatException('local model import field "$key" is required');
  }
  return parsed;
}

DateTime? _optionalDateTime(Object? value) {
  final normalized = _optionalString(value);
  if (normalized == null) {
    return null;
  }
  return DateTime.tryParse(normalized)?.toUtc();
}
