import 'dart:convert';
import 'dart:io';

import 'package:aqli_edge/aqli_edge.dart';
import 'package:path/path.dart' as p;

import '../models/example_models.dart';

const int modelLibrarySchemaVersion = 1;
const int defaultMaxModelLibraryEntries = 32;
const String modelLibraryFilename = 'aqli_edge_model_library.json';
const String modelLibraryEdgeDirectoryProvider = 'AQLI_EDGE_DIR';
const String modelLibraryLoadingStatus = 'Loading saved models';
const String modelLibraryEmptyStatus = 'No saved models';
const String modelLibraryUnavailableStatus = 'Saved models unavailable';

Directory modelLibraryRootDirectory(Directory applicationSupportDirectory) {
  return Directory(p.join(applicationSupportDirectory.path, 'aqli_edge'));
}

/// Persisted collection of recently selected mobile edge models.
class ModelLibrary {
  const ModelLibrary({
    required this.schemaVersion,
    required this.entries,
    required this.updatedAt,
  });

  final int schemaVersion;
  final List<ModelLibraryEntry> entries;
  final DateTime updatedAt;

  factory ModelLibrary.empty({DateTime? updatedAt}) {
    return ModelLibrary(
      schemaVersion: modelLibrarySchemaVersion,
      entries: const [],
      updatedAt: updatedAt ?? DateTime.now().toUtc(),
    );
  }

  factory ModelLibrary.fromJson(Map<String, Object?> json) {
    final schemaVersion = json['schemaVersion'];
    if (schemaVersion is! int || schemaVersion != modelLibrarySchemaVersion) {
      throw const FormatException('unsupported model library schema');
    }
    final rawEntries = json['entries'];
    if (rawEntries is! List) {
      throw const FormatException('model library entries must be a list');
    }
    return ModelLibrary(
      schemaVersion: schemaVersion,
      entries: rawEntries
          .map(
            (entry) => ModelLibraryEntry.fromJson(
              Map<String, Object?>.from(_requiredMap(entry, 'entry')),
            ),
          )
          .toList(),
      updatedAt: _parseTimestamp(_requiredString(json, 'updatedAt')),
    );
  }

  Map<String, Object?> toJson() {
    return {
      'schemaVersion': schemaVersion,
      'updatedAt': updatedAt.toUtc().toIso8601String(),
      'entries': entries.map((entry) => entry.toJson()).toList(),
    };
  }
}

/// Saved model selection metadata used to restore an edge model workflow.
class ModelLibraryEntry {
  const ModelLibraryEntry({
    required this.source,
    required this.format,
    required this.modelPath,
    required this.label,
    required this.createdAt,
    required this.updatedAt,
    this.provider,
    this.sourceId,
    this.originalPath,
    this.modelBytes,
    this.tokenizerPath,
    this.probeSummary,
  });

  final ModelSource source;
  final AqliEdgeModelFormat format;
  final String modelPath;
  final String label;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? provider;
  final String? sourceId;
  final String? originalPath;
  final int? modelBytes;
  final String? tokenizerPath;
  final String? probeSummary;

  String get key {
    return modelLibraryEntryKey(
      source: source,
      format: format,
      modelPath: modelPath,
    );
  }

  factory ModelLibraryEntry.selection({
    required ModelSource source,
    required AqliEdgeModelFormat format,
    required String modelPath,
    String? label,
    String? provider,
    String? sourceId,
    String? originalPath,
    int? modelBytes,
    String? tokenizerPath,
    String? probeSummary,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    final now = (updatedAt ?? DateTime.now()).toUtc();
    final normalizedPath = _requiredNonEmpty(modelPath, 'modelPath');
    final normalizedLabel = label?.trim();
    return ModelLibraryEntry(
      source: source,
      format: format,
      modelPath: normalizedPath,
      label: normalizedLabel == null || normalizedLabel.isEmpty
          ? p.basename(normalizedPath)
          : normalizedLabel,
      createdAt: (createdAt ?? now).toUtc(),
      updatedAt: now,
      provider: _optionalString(provider),
      sourceId: _optionalString(sourceId),
      originalPath: _optionalString(originalPath),
      modelBytes: _optionalPositiveInt(modelBytes),
      tokenizerPath: _optionalString(tokenizerPath),
      probeSummary: _optionalString(probeSummary),
    );
  }

  factory ModelLibraryEntry.fromJson(Map<String, Object?> json) {
    final source = _parseModelSource(_requiredString(json, 'source'));
    final format = AqliEdgeModelFormat.fromValue(json['format']);
    if (format == null) {
      throw const FormatException('unsupported model library entry format');
    }
    return ModelLibraryEntry(
      source: source,
      format: format,
      modelPath: _requiredNonEmpty(
        _requiredString(json, 'modelPath'),
        'modelPath',
      ),
      label: _requiredString(json, 'label'),
      provider: _optionalString(json['provider']),
      sourceId: _optionalString(json['sourceId']),
      originalPath: _optionalString(json['originalPath']),
      modelBytes: _optionalPositiveInt(json['modelBytes']),
      tokenizerPath: _optionalString(json['tokenizerPath']),
      probeSummary: _optionalString(json['probeSummary']),
      createdAt: _parseTimestamp(_requiredString(json, 'createdAt')),
      updatedAt: _parseTimestamp(_requiredString(json, 'updatedAt')),
    );
  }

  Map<String, Object?> toJson() {
    return {
      'source': source.name,
      'format': format.value,
      'modelPath': modelPath,
      'label': label,
      if (provider != null) 'provider': provider,
      if (sourceId != null) 'sourceId': sourceId,
      if (originalPath != null) 'originalPath': originalPath,
      if (modelBytes != null) 'modelBytes': modelBytes,
      if (tokenizerPath != null) 'tokenizerPath': tokenizerPath,
      if (probeSummary != null) 'probeSummary': probeSummary,
      'createdAt': createdAt.toUtc().toIso8601String(),
      'updatedAt': updatedAt.toUtc().toIso8601String(),
    };
  }

  ModelLibraryEntry copyWith({
    DateTime? createdAt,
    DateTime? updatedAt,
    String? originalPath,
    int? modelBytes,
    String? probeSummary,
    String? tokenizerPath,
    bool clearProbeSummary = false,
    bool clearTokenizerPath = false,
  }) {
    return ModelLibraryEntry(
      source: source,
      format: format,
      modelPath: modelPath,
      label: label,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      provider: provider,
      sourceId: sourceId,
      originalPath: originalPath ?? this.originalPath,
      modelBytes: modelBytes ?? this.modelBytes,
      tokenizerPath: clearTokenizerPath
          ? null
          : tokenizerPath ?? this.tokenizerPath,
      probeSummary: clearProbeSummary
          ? null
          : probeSummary ?? this.probeSummary,
    );
  }
}

/// Groups saved model entries by model file format for picker presentation.
class ModelLibraryEntryFormatGroup {
  const ModelLibraryEntryFormatGroup({
    required this.format,
    required this.label,
    required this.entries,
  });

  final AqliEdgeModelFormat format;
  final String label;
  final List<ModelLibraryEntry> entries;
}

class ModelLibraryWriteResult {
  const ModelLibraryWriteResult({
    required this.file,
    required this.library,
    required this.entry,
  });

  final File file;
  final ModelLibrary library;
  final ModelLibraryEntry entry;
}

class ModelLibraryMergeResult {
  const ModelLibraryMergeResult({
    required this.file,
    required this.library,
    required this.inputCount,
    required this.addedEntries,
    required this.updatedEntries,
  });

  final File file;
  final ModelLibrary library;
  final int inputCount;
  final List<ModelLibraryEntry> addedEntries;
  final List<ModelLibraryEntry> updatedEntries;

  bool get changed => addedEntries.isNotEmpty || updatedEntries.isNotEmpty;
}

class ModelLibraryForgetResult {
  const ModelLibraryForgetResult({
    required this.file,
    required this.library,
    required this.removedEntry,
  });

  final File file;
  final ModelLibrary library;
  final ModelLibraryEntry? removedEntry;

  bool get removed => removedEntry != null;
}

class ModelLibraryPruneResult {
  const ModelLibraryPruneResult({
    required this.file,
    required this.library,
    required this.checkedCount,
    required this.removedEntries,
  });

  final File file;
  final ModelLibrary library;
  final int checkedCount;
  final List<ModelLibraryEntry> removedEntries;

  bool get removedAny => removedEntries.isNotEmpty;
}

class ModelLibraryEntryImportMetadata {
  const ModelLibraryEntryImportMetadata({this.originalPath, this.modelBytes});

  final String? originalPath;
  final int? modelBytes;
}

class ModelLibraryHydrateResult {
  const ModelLibraryHydrateResult({
    required this.file,
    required this.library,
    required this.checkedCount,
    required this.hydratedEntries,
  });

  final File file;
  final ModelLibrary library;
  final int checkedCount;
  final List<ModelLibraryEntry> hydratedEntries;

  bool get hydratedAny => hydratedEntries.isNotEmpty;
}

typedef ModelLibraryEntryExists =
    Future<bool> Function(ModelLibraryEntry entry);

typedef ModelLibraryEntryImportMetadataLoader =
    Future<ModelLibraryEntryImportMetadata?> Function(ModelLibraryEntry entry);

String modelLibraryEntryKey({
  required ModelSource source,
  required AqliEdgeModelFormat format,
  required String modelPath,
}) {
  return '${source.name}|${format.value}|${p.normalize(modelPath.trim())}';
}

List<ModelLibraryEntry> upsertModelLibraryEntry(
  Iterable<ModelLibraryEntry> entries,
  ModelLibraryEntry entry, {
  int maxEntries = defaultMaxModelLibraryEntries,
}) {
  if (maxEntries <= 0) {
    return const [];
  }
  final byKey = <String, ModelLibraryEntry>{};
  for (final existing in entries) {
    byKey[existing.key] = existing;
  }
  final previous = byKey[entry.key];
  byKey[entry.key] = previous == null
      ? entry
      : entry.copyWith(
          createdAt: previous.createdAt,
          originalPath: entry.originalPath ?? previous.originalPath,
          modelBytes: entry.modelBytes ?? previous.modelBytes,
        );
  final sorted = byKey.values.toList()
    ..sort((a, b) {
      final updated = b.updatedAt.compareTo(a.updatedAt);
      if (updated != 0) {
        return updated;
      }
      return a.label.compareTo(b.label);
    });
  return sorted.take(maxEntries).toList(growable: false);
}

Future<ModelLibrary> readModelLibrary(Directory rootDir) async {
  final file = File(p.join(rootDir.path, modelLibraryFilename));
  if (!await file.exists()) {
    return ModelLibrary.empty();
  }
  final decoded = jsonDecode(await file.readAsString());
  if (decoded is! Map) {
    throw const FormatException('model library must be a JSON object');
  }
  return ModelLibrary.fromJson(Map<String, Object?>.from(decoded));
}

Future<ModelLibraryWriteResult> rememberModelLibraryEntry({
  required Directory rootDir,
  required ModelLibraryEntry entry,
  DateTime? updatedAt,
  int maxEntries = defaultMaxModelLibraryEntries,
}) async {
  await rootDir.create(recursive: true);
  final current = await readModelLibrary(rootDir);
  final normalizedEntry = entry.copyWith(updatedAt: updatedAt?.toUtc());
  final entries = upsertModelLibraryEntry(
    current.entries,
    normalizedEntry,
    maxEntries: maxEntries,
  );
  final library = ModelLibrary(
    schemaVersion: modelLibrarySchemaVersion,
    entries: entries,
    updatedAt: updatedAt?.toUtc() ?? DateTime.now().toUtc(),
  );
  final file = File(p.join(rootDir.path, modelLibraryFilename));
  const encoder = JsonEncoder.withIndent('  ');
  await _writeTextFileAtomically(
    file,
    '${encoder.convert(library.toJson())}\n',
  );
  return ModelLibraryWriteResult(
    file: file,
    library: library,
    entry: entries.firstWhere((candidate) => candidate.key == entry.key),
  );
}

Future<ModelLibraryMergeResult> mergeModelLibraryEntries({
  required Directory rootDir,
  required ModelLibrary library,
  required Iterable<ModelLibraryEntry> entries,
  DateTime? updatedAt,
  int maxEntries = defaultMaxModelLibraryEntries,
}) async {
  final incoming = entries.toList(growable: false);
  final file = File(p.join(rootDir.path, modelLibraryFilename));
  if (incoming.isEmpty) {
    return ModelLibraryMergeResult(
      file: file,
      library: library,
      inputCount: 0,
      addedEntries: const [],
      updatedEntries: const [],
    );
  }

  final previousByKey = {for (final entry in library.entries) entry.key: entry};
  var mergedEntries = library.entries;
  final added = <ModelLibraryEntry>[];
  final updated = <ModelLibraryEntry>[];
  final timestamp = updatedAt?.toUtc() ?? DateTime.now().toUtc();
  for (final entry in incoming) {
    final normalizedEntry = entry.copyWith(updatedAt: timestamp);
    final previous = previousByKey[normalizedEntry.key];
    if (previous == null) {
      added.add(normalizedEntry);
    } else if (_modelLibraryEntryMetadataChanged(previous, normalizedEntry)) {
      updated.add(normalizedEntry);
    } else {
      continue;
    }
    mergedEntries = upsertModelLibraryEntry(
      mergedEntries,
      normalizedEntry,
      maxEntries: maxEntries,
    );
  }

  if (added.isEmpty && updated.isEmpty) {
    return ModelLibraryMergeResult(
      file: file,
      library: library,
      inputCount: incoming.length,
      addedEntries: const [],
      updatedEntries: const [],
    );
  }

  final mergedLibrary = ModelLibrary(
    schemaVersion: library.schemaVersion,
    entries: mergedEntries,
    updatedAt: timestamp,
  );
  await rootDir.create(recursive: true);
  const encoder = JsonEncoder.withIndent('  ');
  await _writeTextFileAtomically(
    file,
    '${encoder.convert(mergedLibrary.toJson())}\n',
  );
  return ModelLibraryMergeResult(
    file: file,
    library: mergedLibrary,
    inputCount: incoming.length,
    addedEntries: List.unmodifiable(added),
    updatedEntries: List.unmodifiable(updated),
  );
}

Future<ModelLibraryForgetResult> forgetModelLibraryEntry({
  required Directory rootDir,
  required ModelSource source,
  required AqliEdgeModelFormat format,
  required String modelPath,
  DateTime? updatedAt,
}) async {
  final file = File(p.join(rootDir.path, modelLibraryFilename));
  final current = await readModelLibrary(rootDir);
  final key = modelLibraryEntryKey(
    source: source,
    format: format,
    modelPath: modelPath,
  );
  ModelLibraryEntry? removedEntry;
  final entries = <ModelLibraryEntry>[];
  for (final entry in current.entries) {
    if (entry.key == key) {
      removedEntry = entry;
    } else {
      entries.add(entry);
    }
  }
  if (removedEntry == null) {
    return ModelLibraryForgetResult(
      file: file,
      library: current,
      removedEntry: null,
    );
  }

  final library = ModelLibrary(
    schemaVersion: modelLibrarySchemaVersion,
    entries: entries,
    updatedAt: updatedAt?.toUtc() ?? DateTime.now().toUtc(),
  );
  const encoder = JsonEncoder.withIndent('  ');
  await _writeTextFileAtomically(
    file,
    '${encoder.convert(library.toJson())}\n',
  );
  return ModelLibraryForgetResult(
    file: file,
    library: library,
    removedEntry: removedEntry,
  );
}

Future<ModelLibraryPruneResult> pruneMissingModelLibraryEntries({
  required Directory rootDir,
  DateTime? updatedAt,
  ModelLibraryEntryExists? entryExists,
}) async {
  final file = File(p.join(rootDir.path, modelLibraryFilename));
  final current = await readModelLibrary(rootDir);
  final exists = entryExists ?? _defaultModelLibraryEntryExists;
  final kept = <ModelLibraryEntry>[];
  final removed = <ModelLibraryEntry>[];
  for (final entry in current.entries) {
    if (await exists(entry)) {
      kept.add(entry);
    } else {
      removed.add(entry);
    }
  }
  if (removed.isEmpty) {
    return ModelLibraryPruneResult(
      file: file,
      library: current,
      checkedCount: current.entries.length,
      removedEntries: const [],
    );
  }

  final library = ModelLibrary(
    schemaVersion: modelLibrarySchemaVersion,
    entries: kept,
    updatedAt: updatedAt?.toUtc() ?? DateTime.now().toUtc(),
  );
  const encoder = JsonEncoder.withIndent('  ');
  await _writeTextFileAtomically(
    file,
    '${encoder.convert(library.toJson())}\n',
  );
  return ModelLibraryPruneResult(
    file: file,
    library: library,
    checkedCount: current.entries.length,
    removedEntries: removed,
  );
}

Future<ModelLibraryHydrateResult> hydrateLocalModelLibraryImportMetadata({
  required Directory rootDir,
  required ModelLibrary library,
  required ModelLibraryEntryImportMetadataLoader loadImportMetadata,
  DateTime? updatedAt,
}) async {
  final file = File(p.join(rootDir.path, modelLibraryFilename));
  final hydratedEntries = <ModelLibraryEntry>[];
  final entries = <ModelLibraryEntry>[];
  var checkedCount = 0;

  for (final entry in library.entries) {
    if (!_shouldHydrateLocalModelEntry(entry)) {
      entries.add(entry);
      continue;
    }
    checkedCount += 1;
    final metadata = await loadImportMetadata(entry);
    final hydrated = _hydrateLocalModelEntry(entry, metadata);
    entries.add(hydrated);
    if (hydrated != entry) {
      hydratedEntries.add(hydrated);
    }
  }

  if (hydratedEntries.isEmpty) {
    return ModelLibraryHydrateResult(
      file: file,
      library: library,
      checkedCount: checkedCount,
      hydratedEntries: const [],
    );
  }

  final hydratedLibrary = ModelLibrary(
    schemaVersion: library.schemaVersion,
    entries: entries,
    updatedAt: updatedAt?.toUtc() ?? DateTime.now().toUtc(),
  );
  const encoder = JsonEncoder.withIndent('  ');
  await _writeTextFileAtomically(
    file,
    '${encoder.convert(hydratedLibrary.toJson())}\n',
  );
  return ModelLibraryHydrateResult(
    file: file,
    library: hydratedLibrary,
    checkedCount: checkedCount,
    hydratedEntries: List.unmodifiable(hydratedEntries),
  );
}

String modelLibraryUpdatedLogLine(ModelLibraryEntry entry, int count) {
  final suffix = count == 1 ? '1 saved model' : '$count saved models';
  return 'Model library updated: ${entry.label} ($suffix)';
}

String modelLibraryForgotLogLine(ModelLibraryEntry entry, int count) {
  final suffix = switch (count) {
    0 => 'no saved models remain',
    1 => '1 saved model remains',
    _ => '$count saved models remain',
  };
  return 'Forgot saved model: ${entry.label} ($suffix)';
}

String modelLibraryProbeUpdatedLogLine(ModelLibraryEntry entry) {
  return 'Saved model probe updated: ${entry.label}';
}

String modelLibraryStaleTokenizerClearedLogLine(
  ModelLibraryEntry entry,
  String tokenizerPath,
) {
  return 'Cleared stale saved tokenizer metadata for ${entry.label}: '
      '${p.basename(tokenizerPath)}';
}

String modelLibraryForgetMissLogLine(String modelPath) {
  final label = p.basename(modelPath.trim());
  return 'Saved model not found: $label';
}

String modelLibraryPrunedLogLine(ModelLibraryPruneResult result) {
  final removed = result.removedEntries.length;
  if (removed == 0) {
    return 'Saved model cleanup: no missing models found';
  }
  if (removed == 1) {
    return 'Saved model cleanup removed 1 missing model: '
        '${result.removedEntries.single.label}';
  }
  return 'Saved model cleanup removed $removed missing models';
}

String modelLibraryHydratedLogLine(ModelLibraryHydrateResult result) {
  final count = result.hydratedEntries.length;
  if (count == 0) {
    return 'Saved model metadata hydration: no local import manifests found';
  }
  if (count == 1) {
    return 'Saved model metadata hydrated from local import manifest: '
        '${result.hydratedEntries.single.label}';
  }
  return 'Saved model metadata hydrated from local import manifests: '
      '$count models';
}

String modelLibraryStatus(ModelLibrary library) {
  final count = library.entries.length;
  if (count == 0) {
    return modelLibraryEmptyStatus;
  }
  final latest = library.entries.first.label;
  if (count == 1) {
    return '1 saved model: $latest';
  }
  return '$count saved models; latest: $latest';
}

String modelLibraryLoadedLogLine(ModelLibrary library) {
  return 'Model library loaded: ${modelLibraryStatus(library)}';
}

ModelLibraryEntry? latestModelLibraryEntry(
  ModelLibrary library, {
  AqliEdgeModelFormat? preferredFormat,
  bool fallbackToAnyFormat = true,
}) {
  if (preferredFormat != null) {
    for (final entry in library.entries) {
      if (entry.format == preferredFormat) {
        return entry;
      }
    }
  }
  if (!fallbackToAnyFormat) {
    return null;
  }
  return library.entries.isEmpty ? null : library.entries.first;
}

ModelLibraryEntry? findModelLibraryEntry(
  Iterable<ModelLibraryEntry> entries, {
  required ModelSource source,
  required AqliEdgeModelFormat format,
  required String modelPath,
}) {
  final key = modelLibraryEntryKey(
    source: source,
    format: format,
    modelPath: modelPath,
  );
  for (final entry in entries) {
    if (entry.key == key) {
      return entry;
    }
  }
  return null;
}

/// Finds saved tokenizer metadata that can be replayed for a model path.
ModelLibraryEntry? findModelLibraryTokenizerRecoveryEntry(
  Iterable<ModelLibraryEntry> entries, {
  required ModelSource source,
  required AqliEdgeModelFormat format,
  required String modelPath,
}) {
  final entry = findModelLibraryEntry(
    entries,
    source: source,
    format: format,
    modelPath: modelPath,
  );
  if (_optionalString(entry?.tokenizerPath) == null) {
    return null;
  }
  return entry;
}

String modelLibraryTokenizerRecoveryLogLine(ModelLibraryEntry entry) {
  return 'Trying saved tokenizer metadata for ${entry.label}';
}

String modelLibraryUseLatestLogLine(ModelLibraryEntry entry) {
  return 'Using saved model: ${entry.label}';
}

String modelLibraryNoSavedModelLogLine() {
  return 'No saved model available';
}

String modelLibraryEntryMenuLabel(ModelLibraryEntry entry) {
  return '${entry.label} '
      '(${modelLibraryEntrySourceLabel(entry)}, ${entry.format.value})';
}

String modelLibraryFormatGroupLabel(AqliEdgeModelFormat format) {
  return switch (format) {
    AqliEdgeModelFormat.litert => 'LiteRT models',
    AqliEdgeModelFormat.onnx => 'ONNX models',
  };
}

List<ModelLibraryEntryFormatGroup> modelLibraryEntryFormatGroups(
  Iterable<ModelLibraryEntry> entries,
) {
  final grouped = <AqliEdgeModelFormat, List<ModelLibraryEntry>>{};
  for (final entry in entries) {
    (grouped[entry.format] ??= <ModelLibraryEntry>[]).add(entry);
  }
  return [
    for (final item in grouped.entries)
      ModelLibraryEntryFormatGroup(
        format: item.key,
        label: modelLibraryFormatGroupLabel(item.key),
        entries: List.unmodifiable(item.value),
      ),
  ];
}

String modelLibraryEntryCompatibilityLabel(ModelLibraryEntry entry) {
  return modelLibraryEntryCompatibilityBadges(entry).join(' | ');
}

List<String> modelLibraryEntryCompatibilityBadges(ModelLibraryEntry entry) {
  final badges = <String>[entry.format.value];
  if (entry.provider == modelLibraryEdgeDirectoryProvider) {
    badges.add('edge scan');
  } else if (entry.source.isRemote) {
    badges.add('remote cache');
  } else if (entry.originalPath != null) {
    badges.add('sandbox import');
  } else {
    badges.add('direct path');
  }

  if (_optionalString(entry.tokenizerPath) != null) {
    badges.add('tokenizer');
  }
  badges.add(
    _modelLibraryProbeCompatibilityBadge(entry.probeSummary) ?? 'not probed',
  );
  return badges;
}

String modelLibraryEntrySourceLabel(ModelLibraryEntry entry) {
  return entry.provider == modelLibraryEdgeDirectoryProvider
      ? modelLibraryEdgeDirectoryProvider
      : entry.source.label;
}

String? modelLibraryEntryImportDetails(ModelLibraryEntry? entry) {
  if (entry == null || entry.source != ModelSource.local) {
    return null;
  }
  if (entry.provider == modelLibraryEdgeDirectoryProvider) {
    final modelBytes = entry.modelBytes;
    final suffix = modelBytes == null
        ? ''
        : ', ${_formatModelLibraryByteCount(modelBytes)}';
    return 'Discovered by $modelLibraryEdgeDirectoryProvider$suffix';
  }
  final originalPath = _optionalString(entry.originalPath);
  final modelBytes = entry.modelBytes;
  if (originalPath == null && modelBytes == null) {
    return null;
  }
  final parts = <String>[];
  if (originalPath != null) {
    parts.add('from ${p.basename(originalPath)}');
  }
  if (modelBytes != null) {
    parts.add(_formatModelLibraryByteCount(modelBytes));
  }
  return 'Imported ${parts.join(', ')}';
}

String modelLibraryCurrentStatus({
  required bool hasModelPath,
  required ModelLibraryEntry? selectedEntry,
}) {
  if (!hasModelPath) {
    return 'No model selected';
  }
  if (selectedEntry == null) {
    return 'Current model not saved';
  }
  return 'Saved: ${modelLibraryEntryMenuLabel(selectedEntry)}';
}

String _requiredString(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! String || value.trim().isEmpty) {
    throw FormatException('model library field "$key" must be a string');
  }
  return value;
}

Map<Object?, Object?> _requiredMap(Object? value, String key) {
  if (value is! Map) {
    throw FormatException('model library field "$key" must be an object');
  }
  return value;
}

String _requiredNonEmpty(String value, String key) {
  final normalized = value.trim();
  if (normalized.isEmpty) {
    throw FormatException('model library field "$key" must not be empty');
  }
  return normalized;
}

String? _optionalString(Object? value) {
  if (value == null) {
    return null;
  }
  final normalized = value.toString().trim();
  return normalized.isEmpty ? null : normalized;
}

bool _shouldHydrateLocalModelEntry(ModelLibraryEntry entry) {
  return entry.source == ModelSource.local &&
      (entry.originalPath == null || entry.modelBytes == null);
}

ModelLibraryEntry _hydrateLocalModelEntry(
  ModelLibraryEntry entry,
  ModelLibraryEntryImportMetadata? metadata,
) {
  if (metadata == null) {
    return entry;
  }
  final originalPath =
      entry.originalPath ?? _optionalString(metadata.originalPath);
  final modelBytes =
      entry.modelBytes ?? _optionalPositiveInt(metadata.modelBytes);
  if (originalPath == entry.originalPath && modelBytes == entry.modelBytes) {
    return entry;
  }
  return entry.copyWith(originalPath: originalPath, modelBytes: modelBytes);
}

int? _optionalPositiveInt(Object? value) {
  if (value == null) {
    return null;
  }
  final parsed = switch (value) {
    int() => value,
    num() => value.toInt(),
    String() => int.tryParse(value.trim()),
    _ => null,
  };
  if (parsed == null || parsed < 0) {
    return null;
  }
  return parsed;
}

String _formatModelLibraryByteCount(int bytes) {
  if (bytes < 1024) {
    return '$bytes B';
  }
  final kb = bytes / 1024;
  if (kb < 1024) {
    return '${_formatByteAmount(kb)} KB';
  }
  final mb = kb / 1024;
  if (mb < 1024) {
    return '${_formatByteAmount(mb)} MB';
  }
  return '${_formatByteAmount(mb / 1024)} GB';
}

String _formatByteAmount(double value) {
  final rounded = value.toStringAsFixed(value < 10 ? 1 : 0);
  return rounded.endsWith('.0')
      ? rounded.substring(0, rounded.length - 2)
      : rounded;
}

DateTime _parseTimestamp(String value) {
  return DateTime.parse(value).toUtc();
}

ModelSource _parseModelSource(String value) {
  final normalized = value.trim();
  for (final source in ModelSource.values) {
    if (source.name == normalized) {
      return source;
    }
  }
  throw const FormatException('unsupported model library source');
}

bool _modelLibraryEntryMetadataChanged(
  ModelLibraryEntry previous,
  ModelLibraryEntry next,
) {
  return previous.label != next.label ||
      previous.provider != next.provider ||
      previous.sourceId != next.sourceId ||
      previous.originalPath != next.originalPath ||
      previous.modelBytes != next.modelBytes ||
      previous.tokenizerPath != next.tokenizerPath ||
      previous.probeSummary != next.probeSummary;
}

String? _modelLibraryProbeCompatibilityBadge(String? probeSummary) {
  final summary = _optionalString(probeSummary);
  if (summary == null) {
    return null;
  }
  final normalized = summary.toLowerCase();
  if (summary.contains('AQLI_EDGE_BACKEND_NOT_LINKED')) {
    return 'backend missing';
  }
  if (summary.contains('AQLI_EDGE_DELEGATE_NOT_READY')) {
    return 'delegate pending';
  }
  if (normalized.contains('tokenizer') &&
      (normalized.contains('unresolved') ||
          normalized.contains('missing') ||
          normalized.contains('needed'))) {
    return 'needs tokenizer';
  }
  if (normalized.contains('operation not permitted')) {
    return 'needs access';
  }
  if (normalized.contains('unsupported')) {
    return 'unsupported';
  }
  if (normalized.contains('failed') || normalized.contains('error')) {
    return 'probe failed';
  }
  if (summary.contains('AQLI_EDGE_OK') || normalized.contains('ready')) {
    return 'probe ready';
  }
  return 'probe cached';
}

Future<bool> _defaultModelLibraryEntryExists(ModelLibraryEntry entry) async {
  try {
    final type = await FileSystemEntity.type(
      entry.modelPath,
      followLinks: true,
    );
    return type != FileSystemEntityType.notFound;
  } on FileSystemException {
    return true;
  }
}

Future<void> _writeTextFileAtomically(File file, String contents) async {
  await file.parent.create(recursive: true);
  final tmp = File('${file.path}.tmp');
  await tmp.writeAsString(contents, flush: true);
  await tmp.rename(file.path);
}
