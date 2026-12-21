import 'dart:io';

import 'package:path/path.dart' as p;

import 'import_path_helpers.dart';
import 'local_file_path_helpers.dart';

enum LocalMediaPathIssue {
  none,
  notRequired,
  noSelection,
  unsupportedExtension,
  directory,
  missingFile,
}

class LocalMediaPathValidation {
  const LocalMediaPathValidation({
    required this.path,
    required this.issue,
    this.fileSizeBytes,
    this.readyInAppSandbox = false,
    this.willImportForNative = false,
  });

  final String path;
  final LocalMediaPathIssue issue;
  final int? fileSizeBytes;
  final bool readyInAppSandbox;
  final bool willImportForNative;

  bool get ready =>
      issue == LocalMediaPathIssue.none ||
      issue == LocalMediaPathIssue.notRequired;
}

LocalMediaPathValidation validateLocalMediaPath({
  required bool requiredForRun,
  required String mediaPath,
  required Iterable<String> supportedExtensions,
  String? homeDirectory,
  String? importRootPath,
  bool Function(String path)? fileExists,
  bool Function(String path)? directoryExists,
  int? Function(String path)? fileLength,
}) {
  if (!requiredForRun) {
    return const LocalMediaPathValidation(
      path: '',
      issue: LocalMediaPathIssue.notRequired,
    );
  }

  final path = expandedLocalFilePath(mediaPath, homeDirectory: homeDirectory);
  if (path.isEmpty) {
    return const LocalMediaPathValidation(
      path: '',
      issue: LocalMediaPathIssue.noSelection,
    );
  }

  final extension = p.extension(path).replaceFirst('.', '').toLowerCase();
  if (extension.isNotEmpty && !supportedExtensions.contains(extension)) {
    return LocalMediaPathValidation(
      path: path,
      issue: LocalMediaPathIssue.unsupportedExtension,
    );
  }

  final existsAsDirectory =
      directoryExists?.call(path) ?? Directory(path).existsSync();
  if (existsAsDirectory) {
    return LocalMediaPathValidation(
      path: path,
      issue: LocalMediaPathIssue.directory,
    );
  }

  final existsAsFile = fileExists?.call(path) ?? File(path).existsSync();
  if (!existsAsFile) {
    return LocalMediaPathValidation(
      path: path,
      issue: LocalMediaPathIssue.missingFile,
    );
  }

  final readyInAppSandbox = isPathInsideDirectory(
    path: path,
    directoryPath: importRootPath,
  );
  final willImportForNative =
      (importRootPath ?? '').trim().isNotEmpty && !readyInAppSandbox;
  return LocalMediaPathValidation(
    path: path,
    issue: LocalMediaPathIssue.none,
    fileSizeBytes: _localFileLength(path, fileLength),
    readyInAppSandbox: readyInAppSandbox,
    willImportForNative: willImportForNative,
  );
}

int? _localFileLength(String path, int? Function(String path)? fileLength) {
  try {
    final provided = fileLength?.call(path);
    if (provided != null && provided >= 0) {
      return provided;
    }
  } catch (_) {
    // Fall back to filesystem metadata below.
  }

  try {
    return File(path).lengthSync();
  } catch (_) {
    return null;
  }
}
