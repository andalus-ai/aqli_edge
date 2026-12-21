import 'dart:io';

import 'hugging_face_repositories.dart';

enum DownloadDirectoryChoice { useDefault, browse, cancel }

enum DownloadDirectoryResolutionSource { typed, selected, missing }

class DownloadDirectoryTextState {
  const DownloadDirectoryTextState({required this.path, required this.status});

  final String? path;
  final String? status;
}

class DownloadDirectoryResolution {
  const DownloadDirectoryResolution({
    required this.source,
    required this.directory,
  });

  final DownloadDirectoryResolutionSource source;
  final Directory? directory;

  bool get hasDirectory => directory != null;
  bool get fromTypedInput => source == DownloadDirectoryResolutionSource.typed;
  bool get fromStoredSelection =>
      source == DownloadDirectoryResolutionSource.selected;
}

const String downloadDirectorySelectedStatus = 'Directory selected';
const String defaultDownloadDirectoryStatus = 'Using default directory';
const String downloadDirectoryRequiredStatus = 'Directory required';
const String downloadDirectoryPickerAlreadyOpenLogLine =
    'Download directory picker is already open';
const String downloadDirectoryPickerOpeningLogLine =
    'Opening download directory picker';
const String downloadDirectoryPickerCancelledLogLine =
    'Download directory picker cancelled';
const String downloadDirectoryPickerWaitLogLine =
    'Wait for the open download directory picker first';
const String downloadCancelledNoDirectoryLogLine =
    'Download cancelled because no directory was selected';

String? normalizedDownloadDirectoryPath(String? value) {
  final normalized = value?.trim() ?? '';
  return normalized.isEmpty ? null : normalized;
}

DownloadDirectoryTextState downloadDirectoryTextState(String value) {
  final path = normalizedDownloadDirectoryPath(value);
  return DownloadDirectoryTextState(
    path: path,
    status: path == null ? null : downloadDirectorySelectedStatus,
  );
}

Directory? explicitDownloadDirectory({
  required String typedPath,
  required String? selectedPath,
}) {
  return existingDownloadDirectoryResolution(
    typedPath: typedPath,
    selectedPath: selectedPath,
  ).directory;
}

DownloadDirectoryResolution existingDownloadDirectoryResolution({
  required String typedPath,
  required String? selectedPath,
}) {
  final typed = normalizedDownloadDirectoryPath(typedPath);
  if (typed != null) {
    return DownloadDirectoryResolution(
      source: DownloadDirectoryResolutionSource.typed,
      directory: Directory(typed),
    );
  }

  final selected = normalizedDownloadDirectoryPath(selectedPath);
  if (selected != null) {
    return DownloadDirectoryResolution(
      source: DownloadDirectoryResolutionSource.selected,
      directory: Directory(selected),
    );
  }

  return const DownloadDirectoryResolution(
    source: DownloadDirectoryResolutionSource.missing,
    directory: null,
  );
}

String huggingFaceCacheDirectoryName(String repository) {
  final normalized = normalizeHuggingFaceRepository(repository);
  return normalized.isEmpty ? 'model' : normalized.replaceAll('/', '__');
}

String downloadDirectorySelectedLogLine(Directory dir) {
  return 'Download directory selected: ${dir.path}';
}

String defaultDownloadDirectoryLogLine(Directory dir) {
  return 'Using default download directory: ${dir.path}';
}

String downloadDirectoryPickerFailedLogLine(Object error) {
  return 'Download directory picker failed: $error';
}
