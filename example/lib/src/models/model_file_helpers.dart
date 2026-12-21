import 'dart:io';

import 'package:aqli_edge/aqli_edge.dart';
import 'package:path/path.dart' as p;

import 'model_uri.dart';

const List<String> preferredMobileModelExtensions = [
  '.litertlm',
  '.litert',
  '.tflite',
  '.task',
  '.onnx',
  '.bin',
];

const List<String> litertMobileModelExtensions = [
  '.litertlm',
  '.litert',
  '.tflite',
  '.task',
];

const List<String> onnxMobileModelExtensions = ['.onnx'];

List<String> mobileModelExtensionsForFormat(AqliEdgeModelFormat format) {
  return switch (format) {
    AqliEdgeModelFormat.litert => litertMobileModelExtensions,
    AqliEdgeModelFormat.onnx => onnxMobileModelExtensions,
  };
}

const Set<String> mobileRepositorySidecarFilenames = {
  'config.json',
  'generation_config.json',
  'labels.txt',
  'merges.txt',
  'preprocessor_config.json',
  'processor_config.json',
  'special_tokens_map.json',
  'tokenizer.json',
  'tokenizer.model',
  'tokenizer_config.json',
  'vocab.json',
  'vocab.txt',
};

class MobileRepositoryDownloadPlan {
  MobileRepositoryDownloadPlan({
    required Iterable<String> files,
    required Iterable<String> modelFiles,
    required Iterable<String> sidecarFiles,
    required Iterable<String> unsafeFiles,
    required this.ignoredFileCount,
    required this.duplicateFileCount,
  }) : files = List.unmodifiable(files),
       modelFiles = List.unmodifiable(modelFiles),
       sidecarFiles = List.unmodifiable(sidecarFiles),
       unsafeFiles = List.unmodifiable(unsafeFiles);

  final List<String> files;
  final List<String> modelFiles;
  final List<String> sidecarFiles;
  final List<String> unsafeFiles;
  final int ignoredFileCount;
  final int duplicateFileCount;

  bool get hasModelArtifacts => modelFiles.isNotEmpty;
}

List<String> mobileRepositoryDownloadPlanLogLines({
  required int repositoryFileCount,
  required MobileRepositoryDownloadPlan plan,
}) {
  return [
    for (final filename in plan.unsafeFiles)
      'Skipped unsafe repository path: $filename',
    mobileRepositoryDownloadPlanSummary(
      repositoryFileCount: repositoryFileCount,
      plan: plan,
    ),
    if (plan.ignoredFileCount > 0)
      'Skipped ${_counted(plan.ignoredFileCount, 'non-mobile repository file')}',
    if (plan.duplicateFileCount > 0)
      'Skipped ${_counted(plan.duplicateFileCount, 'duplicate repository file')}',
  ];
}

String mobileRepositoryDownloadPlanSummary({
  required int repositoryFileCount,
  required MobileRepositoryDownloadPlan plan,
}) {
  return 'Found ${_counted(repositoryFileCount, 'repository file')}; '
      'downloading ${_counted(plan.modelFiles.length, 'model artifact')} '
      'and ${_counted(plan.sidecarFiles.length, 'sidecar')}';
}

Future<File?> findPrimaryMobileModelFile(
  Directory dir, {
  List<String> preferredExtensions = preferredMobileModelExtensions,
}) async {
  if (!await dir.exists()) {
    return null;
  }
  final files = await dir
      .list(recursive: true)
      .where((entity) => entity is File)
      .cast<File>()
      .toList();
  files.sort((left, right) => left.path.compareTo(right.path));
  for (final extension in preferredExtensions) {
    for (final file in files) {
      if (file.path.toLowerCase().endsWith(extension)) {
        return file;
      }
    }
  }
  return null;
}

Future<String> resolveMobileModelPath(
  String path, {
  List<String> preferredExtensions = preferredMobileModelExtensions,
}) async {
  final normalized = normalizedModelUriOrDefault(path);
  if (isMemoryModelPath(normalized)) {
    return normalized;
  }

  final file = File(normalized);
  if (await file.exists()) {
    return file.path;
  }

  final dir = Directory(normalized);
  if (await dir.exists()) {
    final primary = await findPrimaryMobileModelFile(
      dir,
      preferredExtensions: preferredExtensions,
    );
    if (primary != null) {
      return primary.path;
    }
    throw StateError('directory does not contain a supported model file');
  }

  throw StateError('path does not exist');
}

String repositoryPathForUrl(String repository) {
  return repository
      .trim()
      .split('/')
      .where((part) => part.trim().isNotEmpty)
      .map((part) => Uri.encodeComponent(part.trim()))
      .join('/');
}

int compareRepositoryFiles(
  String left,
  String right, {
  List<String> preferredExtensions = preferredMobileModelExtensions,
}) {
  final leftRank = rankRepositoryFile(
    left,
    preferredExtensions: preferredExtensions,
  );
  final rightRank = rankRepositoryFile(
    right,
    preferredExtensions: preferredExtensions,
  );
  if (leftRank != rightRank) {
    return leftRank.compareTo(rightRank);
  }
  return left.compareTo(right);
}

int rankRepositoryFile(
  String filename, {
  List<String> preferredExtensions = preferredMobileModelExtensions,
}) {
  final lower = filename.toLowerCase();
  for (var i = 0; i < preferredExtensions.length; i++) {
    if (lower.endsWith(preferredExtensions[i])) {
      return i;
    }
  }
  if (isMobileRepositorySidecarFile(lower)) {
    return 20;
  }
  if (lower.endsWith('.txt') || lower.endsWith('.md')) {
    return 90;
  }
  return 50;
}

List<String> mobileRepositoryDownloadFiles(
  Iterable<String> files, {
  List<String> preferredExtensions = preferredMobileModelExtensions,
}) {
  return mobileRepositoryDownloadPlan(
    files,
    preferredExtensions: preferredExtensions,
  ).files;
}

MobileRepositoryDownloadPlan mobileRepositoryDownloadPlan(
  Iterable<String> files, {
  List<String> preferredExtensions = preferredMobileModelExtensions,
}) {
  final selected = <String>[];
  final unsafe = <String>[];
  final seen = <String>{};
  var ignored = 0;
  var duplicates = 0;

  for (final raw in files) {
    final filename = raw.trim();
    if (filename.isEmpty) {
      ignored++;
      continue;
    }
    if (!isSafeRelativePath(filename)) {
      unsafe.add(filename);
      continue;
    }
    if (!isMobileRepositoryArtifact(
      filename,
      preferredExtensions: preferredExtensions,
    )) {
      ignored++;
      continue;
    }
    if (seen.add(filename)) {
      selected.add(filename);
    } else {
      duplicates++;
    }
  }
  selected.sort(
    (left, right) => compareRepositoryFiles(
      left,
      right,
      preferredExtensions: preferredExtensions,
    ),
  );

  final modelFiles = selected
      .where(
        (filename) => isMobileRepositoryModelFile(
          filename,
          preferredExtensions: preferredExtensions,
        ),
      )
      .toList();
  final sidecarFiles = selected
      .where(
        (filename) => !isMobileRepositoryModelFile(
          filename,
          preferredExtensions: preferredExtensions,
        ),
      )
      .toList();

  return MobileRepositoryDownloadPlan(
    files: selected,
    modelFiles: modelFiles,
    sidecarFiles: sidecarFiles,
    unsafeFiles: unsafe,
    ignoredFileCount: ignored,
    duplicateFileCount: duplicates,
  );
}

bool isMobileRepositoryArtifact(
  String filename, {
  List<String> preferredExtensions = preferredMobileModelExtensions,
}) {
  return isMobileRepositoryModelFile(
        filename,
        preferredExtensions: preferredExtensions,
      ) ||
      isMobileRepositorySidecarFile(filename);
}

bool isMobileRepositoryModelFile(
  String filename, {
  List<String> preferredExtensions = preferredMobileModelExtensions,
}) {
  final lower = filename.toLowerCase();
  return preferredExtensions.any((extension) => lower.endsWith(extension));
}

bool isMobileRepositorySidecarFile(String filename) {
  final lower = filename.toLowerCase();
  final basename = p.basename(lower);
  return mobileRepositorySidecarFilenames.contains(basename) ||
      lower.endsWith('.json') ||
      lower.endsWith('.model');
}

bool isSafeRelativePath(String path) {
  final normalized = p.normalize(path);
  return normalized == path &&
      !p.isAbsolute(path) &&
      !path.split('/').contains('..');
}

String compactBody(String body, {int maxLength = 240}) {
  final compact = body.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (compact.length <= maxLength) {
    return compact;
  }
  return '${compact.substring(0, maxLength - 3)}...';
}

String formatByteCount(int bytes) {
  if (bytes <= 0) {
    return '0 B';
  }
  const units = ['B', 'KB', 'MB', 'GB'];
  var value = bytes.toDouble();
  var unitIndex = 0;
  while (value >= 1024 && unitIndex < units.length - 1) {
    value /= 1024;
    unitIndex++;
  }
  final decimals = value >= 10 || unitIndex == 0 ? 0 : 1;
  return '${value.toStringAsFixed(decimals)} ${units[unitIndex]}';
}

String _counted(int count, String singular) {
  return '$count ${count == 1 ? singular : '${singular}s'}';
}
