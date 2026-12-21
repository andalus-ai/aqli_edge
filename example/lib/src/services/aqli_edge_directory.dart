import 'dart:convert';
import 'dart:io';

import 'package:aqli_edge/aqli_edge.dart';
import 'package:path/path.dart' as p;

import '../models/example_models.dart';
import '../models/model_file_helpers.dart';
import 'model_library.dart';

const String aqliEdgeDirectoryEnvironmentKey = 'AQLI_EDGE_DIR';
const String aqliEdgeDirectoryPreferencesFilename =
    'aqli_edge_directory_preferences.json';
const int aqliEdgeDirectoryPreferencesSchemaVersion = 1;
const String _dartDefinedAqliEdgeDirectory = String.fromEnvironment(
  aqliEdgeDirectoryEnvironmentKey,
);
const int defaultAqliEdgeDirectoryScanMaxDepth = 6;
const int defaultAqliEdgeDirectoryScanMaxModels = 128;
const int defaultAqliEdgeDirectoryScanErrorPreviewChars = 180;
const Set<String> _skippedScanDirectoryNames = {
  '.dart_tool',
  '.git',
  '.gradle',
  '.idea',
  'Pods',
  'build',
  'node_modules',
};

/// Describes one mobile-ready model file discovered in an edge directory.
class AqliEdgeDirectoryModel {
  const AqliEdgeDirectoryModel({
    required this.file,
    required this.format,
    required this.bytes,
    required this.modifiedAt,
    required this.label,
  });

  final File file;
  final AqliEdgeModelFormat format;
  final int bytes;
  final DateTime? modifiedAt;
  final String label;

  ModelLibraryEntry toModelLibraryEntry({DateTime? updatedAt}) {
    final timestamp = updatedAt ?? modifiedAt ?? DateTime.now().toUtc();
    return ModelLibraryEntry.selection(
      source: ModelSource.local,
      format: format,
      modelPath: file.path,
      label: label,
      provider: modelLibraryEdgeDirectoryProvider,
      sourceId: file.parent.path,
      originalPath: file.path,
      modelBytes: bytes,
      updatedAt: timestamp,
    );
  }
}

/// Captures the bounded scan result for a configured edge model directory.
class AqliEdgeDirectoryScanResult {
  const AqliEdgeDirectoryScanResult({
    required this.root,
    required this.models,
    required this.checkedFiles,
    required this.skippedDirectories,
    required this.errors,
  });

  final Directory root;
  final List<AqliEdgeDirectoryModel> models;
  final int checkedFiles;
  final int skippedDirectories;
  final List<String> errors;

  bool get hasModels => models.isNotEmpty;
  bool get hasErrors => errors.isNotEmpty;
  Map<AqliEdgeModelFormat, int> get formatCounts =>
      aqliEdgeDirectoryFormatCounts(models);
  String get formatSummary => aqliEdgeDirectoryFormatSummary(models);
}

/// Result of syncing scanned edge directory models into the saved library.
class AqliEdgeDirectoryLibrarySyncResult {
  const AqliEdgeDirectoryLibrarySyncResult({
    required this.scan,
    required this.library,
    required this.merge,
  });

  final AqliEdgeDirectoryScanResult scan;
  final ModelLibrary library;
  final ModelLibraryMergeResult? merge;

  bool get changed => merge?.changed ?? false;
}

/// Persisted user override for the edge directory used by the example app.
class AqliEdgeDirectoryPreferences {
  const AqliEdgeDirectoryPreferences({
    required this.schemaVersion,
    required this.selectedPath,
    required this.updatedAt,
  });

  final int schemaVersion;
  final String? selectedPath;
  final DateTime updatedAt;

  bool get hasSelectedPath => selectedPath != null;

  factory AqliEdgeDirectoryPreferences.empty({DateTime? updatedAt}) {
    return AqliEdgeDirectoryPreferences(
      schemaVersion: aqliEdgeDirectoryPreferencesSchemaVersion,
      selectedPath: null,
      updatedAt: updatedAt ?? DateTime.now().toUtc(),
    );
  }

  factory AqliEdgeDirectoryPreferences.selection({
    required String selectedPath,
    DateTime? updatedAt,
  }) {
    return AqliEdgeDirectoryPreferences(
      schemaVersion: aqliEdgeDirectoryPreferencesSchemaVersion,
      selectedPath: normalizedAqliEdgeDirectoryPath(selectedPath),
      updatedAt: updatedAt ?? DateTime.now().toUtc(),
    );
  }

  factory AqliEdgeDirectoryPreferences.fromJson(Map<String, Object?> json) {
    final schemaVersion = json['schemaVersion'];
    if (schemaVersion is! int ||
        schemaVersion != aqliEdgeDirectoryPreferencesSchemaVersion) {
      throw const FormatException(
        'unsupported edge directory preferences schema',
      );
    }
    final selectedPath = normalizedAqliEdgeDirectoryPath(
      json['selectedPath']?.toString(),
    );
    return AqliEdgeDirectoryPreferences(
      schemaVersion: schemaVersion,
      selectedPath: selectedPath,
      updatedAt: DateTime.parse(json['updatedAt'].toString()).toUtc(),
    );
  }

  Map<String, Object?> toJson() {
    return {
      'schemaVersion': schemaVersion,
      'updatedAt': updatedAt.toUtc().toIso8601String(),
      if (selectedPath != null) 'selectedPath': selectedPath,
    };
  }
}

String? configuredAqliEdgeDirectoryPath({
  String dartDefinedPath = _dartDefinedAqliEdgeDirectory,
  Map<String, String>? environment,
}) {
  final fromDartDefine = dartDefinedPath.trim();
  if (fromDartDefine.isNotEmpty) {
    return fromDartDefine;
  }
  final fromEnvironment =
      (environment ?? Platform.environment)[aqliEdgeDirectoryEnvironmentKey]
          ?.trim() ??
      '';
  return fromEnvironment.isEmpty ? null : fromEnvironment;
}

String? normalizedAqliEdgeDirectoryPath(String? path) {
  final normalized = path?.trim();
  return normalized == null || normalized.isEmpty ? null : normalized;
}

String? effectiveAqliEdgeDirectoryPath({
  required String? configuredPath,
  String? selectedPath,
}) {
  return normalizedAqliEdgeDirectoryPath(selectedPath) ??
      normalizedAqliEdgeDirectoryPath(configuredPath);
}

Directory? configuredAqliEdgeDirectory({
  String dartDefinedPath = _dartDefinedAqliEdgeDirectory,
  Map<String, String>? environment,
  String? selectedPath,
}) {
  final path = effectiveAqliEdgeDirectoryPath(
    selectedPath: selectedPath,
    configuredPath: configuredAqliEdgeDirectoryPath(
      dartDefinedPath: dartDefinedPath,
      environment: environment,
    ),
  );
  return path == null ? null : Directory(path);
}

Future<AqliEdgeDirectoryScanResult?> scanConfiguredAqliEdgeDirectory({
  String dartDefinedPath = _dartDefinedAqliEdgeDirectory,
  Map<String, String>? environment,
  String? selectedPath,
  int maxDepth = defaultAqliEdgeDirectoryScanMaxDepth,
  int maxModels = defaultAqliEdgeDirectoryScanMaxModels,
}) async {
  final directory = configuredAqliEdgeDirectory(
    dartDefinedPath: dartDefinedPath,
    environment: environment,
    selectedPath: selectedPath,
  );
  if (directory == null) {
    return null;
  }
  return scanAqliEdgeDirectoryModels(
    directory,
    maxDepth: maxDepth,
    maxModels: maxModels,
  );
}

Future<AqliEdgeDirectoryLibrarySyncResult?>
syncConfiguredAqliEdgeDirectoryModelLibrary({
  required Directory rootDir,
  required ModelLibrary library,
  String dartDefinedPath = _dartDefinedAqliEdgeDirectory,
  Map<String, String>? environment,
  String? selectedPath,
  int maxDepth = defaultAqliEdgeDirectoryScanMaxDepth,
  int maxModels = defaultAqliEdgeDirectoryScanMaxModels,
}) async {
  final scan = await scanConfiguredAqliEdgeDirectory(
    dartDefinedPath: dartDefinedPath,
    environment: environment,
    selectedPath: selectedPath,
    maxDepth: maxDepth,
    maxModels: maxModels,
  );
  if (scan == null) {
    return null;
  }
  if (!scan.hasModels) {
    return AqliEdgeDirectoryLibrarySyncResult(
      scan: scan,
      library: library,
      merge: null,
    );
  }
  final merge = await mergeModelLibraryEntries(
    rootDir: rootDir,
    library: library,
    entries: scan.models.map((model) => model.toModelLibraryEntry()),
  );
  return AqliEdgeDirectoryLibrarySyncResult(
    scan: scan,
    library: merge.library,
    merge: merge,
  );
}

Future<AqliEdgeDirectoryPreferences> readAqliEdgeDirectoryPreferences(
  Directory rootDir,
) async {
  final file = File(p.join(rootDir.path, aqliEdgeDirectoryPreferencesFilename));
  try {
    if (!await file.exists()) {
      return AqliEdgeDirectoryPreferences.empty();
    }
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! Map) {
      return AqliEdgeDirectoryPreferences.empty();
    }
    return AqliEdgeDirectoryPreferences.fromJson(
      Map<String, Object?>.from(decoded),
    );
  } on FormatException {
    return AqliEdgeDirectoryPreferences.empty();
  } on FileSystemException {
    return AqliEdgeDirectoryPreferences.empty();
  }
}

Future<File> writeAqliEdgeDirectoryPreferences({
  required Directory rootDir,
  required AqliEdgeDirectoryPreferences preferences,
}) async {
  await rootDir.create(recursive: true);
  final file = File(p.join(rootDir.path, aqliEdgeDirectoryPreferencesFilename));
  const encoder = JsonEncoder.withIndent('  ');
  await _writeTextFileAtomically(
    file,
    '${encoder.convert(preferences.toJson())}\n',
  );
  return file;
}

Future<AqliEdgeDirectoryScanResult> scanAqliEdgeDirectoryModels(
  Directory root, {
  int maxDepth = defaultAqliEdgeDirectoryScanMaxDepth,
  int maxModels = defaultAqliEdgeDirectoryScanMaxModels,
}) async {
  if (maxDepth < 0 || maxModels <= 0) {
    return AqliEdgeDirectoryScanResult(
      root: root,
      models: const [],
      checkedFiles: 0,
      skippedDirectories: 0,
      errors: const [],
    );
  }

  final models = <AqliEdgeDirectoryModel>[];
  final errors = <String>[];
  var checkedFiles = 0;
  var skippedDirectories = 0;

  if (!await _safeDirectoryExists(root)) {
    return AqliEdgeDirectoryScanResult(
      root: root,
      models: const [],
      checkedFiles: 0,
      skippedDirectories: 0,
      errors: ['Directory does not exist: ${root.path}'],
    );
  }

  final pending = <({Directory directory, int depth})>[
    (directory: root, depth: 0),
  ];
  while (pending.isNotEmpty) {
    final current = pending.removeLast();
    await for (final entity in _safeListDirectory(current.directory, errors)) {
      if (entity is Directory) {
        if (current.depth >= maxDepth || _shouldSkipDirectory(entity)) {
          skippedDirectories += 1;
          continue;
        }
        pending.add((directory: entity, depth: current.depth + 1));
        continue;
      }
      if (entity is! File) {
        continue;
      }

      checkedFiles += 1;
      final format = AqliEdgeModelFormat.fromPath(entity.path);
      if (format == null || !isMobileRepositoryModelFile(entity.path)) {
        continue;
      }
      models.add(
        AqliEdgeDirectoryModel(
          file: entity,
          format: format,
          bytes: await _safeFileLength(entity),
          modifiedAt: await _safeFileModified(entity),
          label: _modelLabel(root: root, file: entity),
        ),
      );
      if (models.length >= maxModels) {
        break;
      }
    }
    if (models.length >= maxModels) {
      break;
    }
  }

  models.sort(_compareScannedModels);
  return AqliEdgeDirectoryScanResult(
    root: root,
    models: List.unmodifiable(models),
    checkedFiles: checkedFiles,
    skippedDirectories: skippedDirectories,
    errors: List.unmodifiable(errors),
  );
}

Map<AqliEdgeModelFormat, int> aqliEdgeDirectoryFormatCounts(
  Iterable<AqliEdgeDirectoryModel> models,
) {
  final counts = <AqliEdgeModelFormat, int>{};
  for (final model in models) {
    counts[model.format] = (counts[model.format] ?? 0) + 1;
  }
  return Map.unmodifiable({
    for (final format in AqliEdgeModelFormat.values)
      if ((counts[format] ?? 0) > 0) format: counts[format]!,
  });
}

String aqliEdgeDirectoryFormatSummary(Iterable<AqliEdgeDirectoryModel> models) {
  final counts = aqliEdgeDirectoryFormatCounts(models);
  if (counts.isEmpty) {
    return 'no formats';
  }
  return counts.entries
      .map((entry) => '${entry.value} ${entry.key.value}')
      .join(', ');
}

String aqliEdgeDirectoryScanLogLine(AqliEdgeDirectoryScanResult result) {
  final modelCount = result.models.length;
  final modelLabel = modelCount == 1 ? 'model' : 'models';
  final formatSuffix = modelCount == 0 ? '' : ' (${result.formatSummary})';
  final errorSuffix = result.hasErrors
      ? '; ${result.errors.length} scan errors'
      : '';
  return 'AQLI_EDGE_DIR scan: $modelCount $modelLabel$formatSuffix in '
      '${result.root.path} (${result.checkedFiles} files checked$errorSuffix)';
}

String aqliEdgeDirectoryScanDetails(
  AqliEdgeDirectoryScanResult result, {
  int maxErrorChars = defaultAqliEdgeDirectoryScanErrorPreviewChars,
}) {
  if (!result.hasErrors) {
    return 'No scan errors';
  }
  final count = result.errors.length;
  final label = count == 1 ? 'scan error' : 'scan errors';
  final first = _compactScanError(result.errors.first, maxChars: maxErrorChars);
  final remaining = count > 1 ? '; ${count - 1} more' : '';
  return '$count $label: $first$remaining';
}

String? aqliEdgeDirectoryScannedAtLabel(DateTime? scannedAt) {
  return scannedAt?.toUtc().toIso8601String();
}

String aqliEdgeDirectoryScanMergedLogLine(ModelLibraryMergeResult result) {
  final added = result.addedEntries.length;
  final updated = result.updatedEntries.length;
  return 'AQLI_EDGE_DIR library sync: $added added, $updated updated';
}

String aqliEdgeDirectoryStatus({
  required String? configuredPath,
  String? selectedPath,
  bool syncing = false,
}) {
  final selected = normalizedAqliEdgeDirectoryPath(selectedPath);
  if (selected != null) {
    return syncing ? 'Syncing selected: $selected' : 'Selected: $selected';
  }
  final configured = normalizedAqliEdgeDirectoryPath(configuredPath);
  if (configured == null) {
    return 'Not configured';
  }
  return syncing ? 'Syncing: $configured' : 'Configured: $configured';
}

String aqliEdgeDirectoryScanStatus({
  required String? configuredPath,
  bool scanning = false,
}) {
  final path = configuredPath?.trim();
  if (path == null || path.isEmpty) {
    return 'Not configured';
  }
  return scanning ? 'Scanning' : 'Not scanned';
}

String aqliEdgeDirectoryLibrarySyncStatus(
  AqliEdgeDirectoryLibrarySyncResult result, {
  ModelLibraryEntry? selectedEntry,
}) {
  final modelCount = result.scan.models.length;
  if (modelCount == 0) {
    return result.scan.hasErrors
        ? 'No mobile models found; ${result.scan.errors.length} scan errors'
        : 'No mobile models found';
  }

  final modelLabel = modelCount == 1 ? 'mobile model' : 'mobile models';
  final parts = <String>[
    '$modelCount $modelLabel (${result.scan.formatSummary})',
  ];
  if (selectedEntry != null) {
    parts.add('selected ${selectedEntry.label}');
  } else {
    final merge = result.merge;
    if (merge != null) {
      if (merge.changed) {
        parts.add(
          '${merge.addedEntries.length} added, '
          '${merge.updatedEntries.length} updated',
        );
      } else {
        parts.add('already synced');
      }
    }
  }
  if (result.scan.hasErrors) {
    parts.add('${result.scan.errors.length} scan errors');
  }
  return parts.join('; ');
}

ModelLibraryEntry? aqliEdgeDirectoryAutoSelection({
  required ModelLibrary library,
  required bool hasCurrentModel,
  AqliEdgeModelFormat? preferredFormat,
}) {
  if (hasCurrentModel) {
    return null;
  }
  return latestAqliEdgeDirectoryModelLibraryEntry(
    library,
    preferredFormat: preferredFormat,
  );
}

ModelLibraryEntry? latestAqliEdgeDirectoryModelLibraryEntry(
  ModelLibrary library, {
  AqliEdgeModelFormat? preferredFormat,
  bool fallbackToAnyFormat = true,
}) {
  if (preferredFormat != null) {
    for (final entry in library.entries) {
      if (entry.provider == modelLibraryEdgeDirectoryProvider &&
          entry.format == preferredFormat) {
        return entry;
      }
    }
  }
  if (!fallbackToAnyFormat) {
    return null;
  }
  for (final entry in library.entries) {
    if (entry.provider == modelLibraryEdgeDirectoryProvider) {
      return entry;
    }
  }
  return null;
}

ModelLibraryEntry? aqliEdgeDirectoryStartupSelection({
  required ModelLibrary library,
  required bool hasCurrentModel,
  AqliEdgeModelFormat? preferredFormat,
}) {
  return aqliEdgeDirectoryAutoSelection(
    library: library,
    hasCurrentModel: hasCurrentModel,
    preferredFormat: preferredFormat,
  );
}

String aqliEdgeDirectoryStartupSelectedLogLine(ModelLibraryEntry entry) {
  return 'AQLI_EDGE_DIR startup model selected: ${entry.label}';
}

String aqliEdgeDirectoryFormatSelectedLogLine(ModelLibraryEntry entry) {
  return 'AQLI_EDGE_DIR ${entry.format.value} model selected: ${entry.label}';
}

String aqliEdgeDirectoryFormatSelectionMissLogLine(AqliEdgeModelFormat format) {
  return 'No saved AQLI_EDGE_DIR ${format.value} model available';
}

bool _shouldSkipDirectory(Directory directory) {
  return _skippedScanDirectoryNames.contains(p.basename(directory.path));
}

Stream<FileSystemEntity> _safeListDirectory(
  Directory directory,
  List<String> errors,
) async* {
  try {
    await for (final entity in directory.list(followLinks: false)) {
      yield entity;
    }
  } on FileSystemException catch (error) {
    errors.add('${directory.path}: ${error.message}');
  }
}

Future<bool> _safeDirectoryExists(Directory directory) async {
  try {
    return await directory.exists();
  } on FileSystemException {
    return false;
  }
}

Future<int> _safeFileLength(File file) async {
  try {
    return await file.length();
  } on FileSystemException {
    return 0;
  }
}

Future<DateTime?> _safeFileModified(File file) async {
  try {
    return (await file.lastModified()).toUtc();
  } on FileSystemException {
    return null;
  }
}

String _modelLabel({required Directory root, required File file}) {
  final relative = p.relative(file.path, from: root.path);
  if (relative.isEmpty || relative.startsWith('..')) {
    return p.basename(file.path);
  }
  return relative;
}

int _compareScannedModels(
  AqliEdgeDirectoryModel left,
  AqliEdgeDirectoryModel right,
) {
  final leftModified = left.modifiedAt;
  final rightModified = right.modifiedAt;
  if (leftModified != null && rightModified != null) {
    final modified = rightModified.compareTo(leftModified);
    if (modified != 0) {
      return modified;
    }
  } else if (leftModified != null) {
    return -1;
  } else if (rightModified != null) {
    return 1;
  }
  return left.label.compareTo(right.label);
}

String _compactScanError(String value, {required int maxChars}) {
  final compacted = value.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (maxChars <= 0 || compacted.length <= maxChars) {
    return compacted;
  }
  return '${compacted.substring(0, maxChars)}...';
}

Future<void> _writeTextFileAtomically(File file, String contents) async {
  await file.parent.create(recursive: true);
  final tmp = File('${file.path}.tmp');
  await tmp.writeAsString(contents, flush: true);
  await tmp.rename(file.path);
}
