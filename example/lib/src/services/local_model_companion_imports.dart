import 'dart:io';

import 'package:aqli_edge/aqli_edge_profile.dart';
import 'package:path/path.dart' as p;

import '../models/model_file_helpers.dart';
import 'local_file_copy.dart';
import 'local_tokenizer_discovery.dart';

enum CompanionModelSidecarImportOutcome {
  alreadyImported,
  imported,
  missing,
  skipped,
}

class CompanionModelSidecarImportResult {
  const CompanionModelSidecarImportResult({
    required this.filename,
    required this.outcome,
    required this.target,
    this.source,
    this.copy,
    this.error,
  });

  final String filename;
  final CompanionModelSidecarImportOutcome outcome;
  final File target;
  final File? source;
  final LocalFileCopyResult? copy;
  final Object? error;

  bool get ready =>
      outcome == CompanionModelSidecarImportOutcome.alreadyImported ||
      outcome == CompanionModelSidecarImportOutcome.imported;
}

enum CompanionTokenizerImportOutcome {
  alreadyImported,
  imported,
  missing,
  skipped,
}

class CompanionTokenizerImportResult {
  const CompanionTokenizerImportResult({
    required this.outcome,
    required this.target,
    this.source,
    this.copy,
    this.error,
    this.sidecars = const [],
  });

  final CompanionTokenizerImportOutcome outcome;
  final File target;
  final File? source;
  final LocalFileCopyResult? copy;
  final Object? error;
  final List<CompanionModelSidecarImportResult> sidecars;

  bool get ready =>
      outcome == CompanionTokenizerImportOutcome.alreadyImported ||
      outcome == CompanionTokenizerImportOutcome.imported;
}

class SelectedTokenizerImportResult {
  SelectedTokenizerImportResult({
    required this.tokenizer,
    required Iterable<CompanionModelSidecarImportResult> sidecars,
  }) : sidecars = List.unmodifiable(sidecars);

  final LocalFileCopyResult tokenizer;
  final List<CompanionModelSidecarImportResult> sidecars;
}

String companionTokenizerImportLogLine(CompanionTokenizerImportResult result) {
  switch (result.outcome) {
    case CompanionTokenizerImportOutcome.alreadyImported:
      return 'Using tokenizer already beside imported model: '
          '${result.target.path}';
    case CompanionTokenizerImportOutcome.imported:
      final source = result.source?.path;
      final sourceSuffix = source == null ? '' : ' from $source';
      final cachePrefix = result.copy?.cached == true
          ? 'Using cached tokenizer'
          : 'Tokenizer imported';
      return '$cachePrefix$sourceSuffix to ${result.target.path}';
    case CompanionTokenizerImportOutcome.missing:
      return 'No readable companion tokenizer.json found';
    case CompanionTokenizerImportOutcome.skipped:
      final error = result.error ?? 'unknown error';
      final source = result.source?.path;
      final sourceSuffix = source == null ? '' : ' from $source';
      return 'Companion tokenizer import skipped$sourceSuffix: $error';
  }
}

String companionTokenizerImportStatus(CompanionTokenizerImportResult result) {
  switch (result.outcome) {
    case CompanionTokenizerImportOutcome.alreadyImported:
    case CompanionTokenizerImportOutcome.imported:
      return 'Ready: tokenizer.json';
    case CompanionTokenizerImportOutcome.missing:
      return 'Autodetect unavailable';
    case CompanionTokenizerImportOutcome.skipped:
      final error = result.error ?? 'unknown error';
      return 'Tokenizer import skipped: ${compactBody('$error')}';
  }
}

String companionTokenizerMissingDetailedLogLine(String sourceModelPath) {
  return 'No readable companion tokenizer.json found for '
      '${p.basename(sourceModelPath)}; native preview can still run token '
      'ids, and the tokenizer button can import tokenizer.json when text '
      'decoding is needed';
}

Iterable<String> companionTokenizerImportLogLines(
  CompanionTokenizerImportResult result, {
  required String sourceModelPath,
}) sync* {
  if (result.outcome == CompanionTokenizerImportOutcome.missing) {
    yield companionTokenizerMissingDetailedLogLine(sourceModelPath);
  } else {
    yield companionTokenizerImportLogLine(result);
  }
  yield* companionModelSidecarImportLogLines(result.sidecars);
}

String selectedTokenizerFilenameMismatchLogLine(String path) {
  return 'Selected tokenizer file is not named tokenizer.json: $path';
}

String selectedTokenizerImportStatus(SelectedTokenizerImportResult result) {
  return 'Ready: ${p.basename(result.tokenizer.file.path)}';
}

String selectedTokenizerReadyLogLine(SelectedTokenizerImportResult result) {
  return 'Tokenizer ready for native runtime: ${result.tokenizer.file.path}';
}

Iterable<String> selectedTokenizerImportLogLines(
  SelectedTokenizerImportResult result,
) sync* {
  yield* companionModelSidecarImportLogLines(result.sidecars);
  yield selectedTokenizerReadyLogLine(result);
}

String companionModelSidecarImportLogLine(
  CompanionModelSidecarImportResult result,
) {
  switch (result.outcome) {
    case CompanionModelSidecarImportOutcome.alreadyImported:
      return 'Using model sidecar already beside imported model: '
          '${result.target.path}';
    case CompanionModelSidecarImportOutcome.imported:
      final source = result.source?.path;
      final sourceSuffix = source == null ? '' : ' from $source';
      final cachePrefix = result.copy?.cached == true
          ? 'Using cached model sidecar'
          : 'Model sidecar imported';
      return '$cachePrefix ${result.filename}$sourceSuffix to '
          '${result.target.path}';
    case CompanionModelSidecarImportOutcome.missing:
      return 'No readable companion model sidecar found: ${result.filename}';
    case CompanionModelSidecarImportOutcome.skipped:
      final error = result.error ?? 'unknown error';
      final source = result.source?.path;
      final sourceSuffix = source == null ? '' : ' from $source';
      return 'Companion model sidecar import skipped '
          '${result.filename}$sourceSuffix: $error';
  }
}

Iterable<String> companionModelSidecarImportLogLines(
  Iterable<CompanionModelSidecarImportResult> results,
) sync* {
  for (final result in results) {
    if (result.outcome == CompanionModelSidecarImportOutcome.missing) {
      continue;
    }
    yield companionModelSidecarImportLogLine(result);
  }
}

Future<CompanionTokenizerImportResult> importCompanionTokenizerIfAvailable({
  required File sourceModel,
  required File importedModel,
  void Function(String message)? onLog,
}) async {
  final target = File(p.join(importedModel.parent.path, 'tokenizer.json'));
  final tokenizerSource = await findCompanionTokenizerFile(sourceModel);
  if (await _safeFileExists(target)) {
    final sidecars =
        await importCompanionModelSidecarsFromDirectoriesIfAvailable(
          sourceDirectories: _companionSidecarSourceDirectories(
            sourceModel: sourceModel,
            tokenizerSource: tokenizerSource ?? target,
          ),
          targetDirectory: importedModel.parent,
          onLog: onLog,
        );
    return CompanionTokenizerImportResult(
      outcome: CompanionTokenizerImportOutcome.alreadyImported,
      target: target,
      source: target,
      sidecars: sidecars,
    );
  }

  if (tokenizerSource == null) {
    final sidecars =
        await importCompanionModelSidecarsFromDirectoriesIfAvailable(
          sourceDirectories: _companionSidecarSourceDirectories(
            sourceModel: sourceModel,
          ),
          targetDirectory: importedModel.parent,
          onLog: onLog,
        );
    return CompanionTokenizerImportResult(
      outcome: CompanionTokenizerImportOutcome.missing,
      target: target,
      sidecars: sidecars,
    );
  }

  try {
    final copy = await copyLocalFileIfNeeded(
      tokenizerSource,
      target,
      label: 'tokenizer',
      onLog: onLog,
    );
    final sidecars =
        await importCompanionModelSidecarsFromDirectoriesIfAvailable(
          sourceDirectories: _companionSidecarSourceDirectories(
            sourceModel: sourceModel,
            tokenizerSource: tokenizerSource,
          ),
          targetDirectory: importedModel.parent,
          onLog: onLog,
        );
    return CompanionTokenizerImportResult(
      outcome: CompanionTokenizerImportOutcome.imported,
      target: target,
      source: tokenizerSource,
      copy: copy,
      sidecars: sidecars,
    );
  } catch (error) {
    return CompanionTokenizerImportResult(
      outcome: CompanionTokenizerImportOutcome.skipped,
      target: target,
      source: tokenizerSource,
      error: error,
    );
  }
}

Future<List<CompanionModelSidecarImportResult>>
importCompanionModelSidecarsIfAvailable({
  required Directory sourceDirectory,
  required Directory targetDirectory,
  Iterable<String> filenames = defaultAqliEdgeModelSidecarFiles,
  void Function(String message)? onLog,
}) async {
  return importCompanionModelSidecarsFromDirectoriesIfAvailable(
    sourceDirectories: [sourceDirectory],
    targetDirectory: targetDirectory,
    filenames: filenames,
    onLog: onLog,
  );
}

Future<List<CompanionModelSidecarImportResult>>
importCompanionModelSidecarsForTokenizerSelection({
  required File sourceModel,
  required File selectedTokenizer,
  required File importedModel,
  Iterable<String> filenames = defaultAqliEdgeModelSidecarFiles,
  void Function(String message)? onLog,
}) async {
  return importCompanionModelSidecarsFromDirectoriesIfAvailable(
    sourceDirectories: _companionSidecarSourceDirectories(
      sourceModel: sourceModel,
      tokenizerSource: selectedTokenizer,
    ),
    targetDirectory: importedModel.parent,
    filenames: filenames,
    onLog: onLog,
  );
}

Future<SelectedTokenizerImportResult> importSelectedTokenizerForNative({
  required File sourceModel,
  required File selectedTokenizer,
  required File importedModel,
  void Function(String message)? onLog,
}) async {
  final importedTokenizer = await copyLocalFileIfNeeded(
    selectedTokenizer,
    File(p.join(importedModel.parent.path, 'tokenizer.json')),
    label: 'tokenizer',
    onLog: onLog,
  );
  final sidecars = await importCompanionModelSidecarsForTokenizerSelection(
    sourceModel: sourceModel,
    selectedTokenizer: selectedTokenizer,
    importedModel: importedModel,
    onLog: onLog,
  );
  return SelectedTokenizerImportResult(
    tokenizer: importedTokenizer,
    sidecars: sidecars,
  );
}

/// Restores a previously discovered tokenizer beside a native model.
Future<SelectedTokenizerImportResult?> restoreKnownTokenizerForNative({
  required File sourceModel,
  required File knownTokenizer,
  required File importedModel,
  void Function(String message)? onLog,
}) async {
  if (!await _safeFileExists(importedModel) ||
      !await _safeFileExists(knownTokenizer)) {
    return null;
  }
  return importSelectedTokenizerForNative(
    sourceModel: sourceModel,
    selectedTokenizer: knownTokenizer,
    importedModel: importedModel,
    onLog: onLog,
  );
}

Future<List<CompanionModelSidecarImportResult>>
importCompanionModelSidecarsFromDirectoriesIfAvailable({
  required Iterable<Directory> sourceDirectories,
  required Directory targetDirectory,
  Iterable<String> filenames = defaultAqliEdgeModelSidecarFiles,
  void Function(String message)? onLog,
}) async {
  final results = <CompanionModelSidecarImportResult>[];
  final directories = <Directory>[];
  final seenDirectories = <String>{};

  for (final directory in sourceDirectories) {
    final normalized = p.normalize(directory.path);
    if (normalized.trim().isEmpty || !seenDirectories.add(normalized)) {
      continue;
    }
    directories.add(directory);
  }

  for (final filename in _safeCompanionModelSidecarFilenames(filenames)) {
    File? source;

    final target = File(p.join(targetDirectory.path, filename));
    if (await _safeFileExists(target)) {
      results.add(
        CompanionModelSidecarImportResult(
          filename: filename,
          outcome: CompanionModelSidecarImportOutcome.alreadyImported,
          target: target,
          source: target,
        ),
      );
      continue;
    }

    for (final directory in directories) {
      final candidate = File(p.join(directory.path, filename));
      if (await _safeFileExists(candidate)) {
        source = candidate;
        break;
      }
    }

    if (source == null) {
      results.add(
        CompanionModelSidecarImportResult(
          filename: filename,
          outcome: CompanionModelSidecarImportOutcome.missing,
          target: target,
        ),
      );
      continue;
    }

    try {
      final copy = await copyLocalFileIfNeeded(
        source,
        target,
        label: 'model sidecar $filename',
        onLog: onLog,
      );
      results.add(
        CompanionModelSidecarImportResult(
          filename: filename,
          outcome: CompanionModelSidecarImportOutcome.imported,
          target: target,
          source: source,
          copy: copy,
        ),
      );
    } catch (error) {
      results.add(
        CompanionModelSidecarImportResult(
          filename: filename,
          outcome: CompanionModelSidecarImportOutcome.skipped,
          target: target,
          source: source,
          error: error,
        ),
      );
    }
  }

  return List.unmodifiable(results);
}

List<Directory> _companionSidecarSourceDirectories({
  required File sourceModel,
  File? tokenizerSource,
}) {
  final directories = <Directory>[];
  final seen = <String>{};

  void addDirectory(String path) {
    final normalized = p.normalize(path);
    if (normalized.trim().isEmpty || !seen.add(normalized)) {
      return;
    }
    directories.add(Directory(normalized));
  }

  addDirectory(p.dirname(sourceModel.path));
  if (tokenizerSource != null) {
    addDirectory(p.dirname(tokenizerSource.path));
  }
  return directories;
}

Iterable<String> _safeCompanionModelSidecarFilenames(
  Iterable<String> filenames,
) sync* {
  final seen = <String>{};

  for (final rawFilename in filenames) {
    final filename = rawFilename.trim();
    if (filename.isEmpty ||
        p.basename(filename) != filename ||
        filename == 'tokenizer.json' ||
        !seen.add(filename)) {
      continue;
    }
    yield filename;
  }
}

Future<bool> _safeFileExists(File file) async {
  try {
    return await file.exists();
  } on FileSystemException {
    return false;
  }
}
