import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/example_models.dart';
import 'import_path_helpers.dart';
import 'local_file_copy.dart';
import 'local_file_path_helpers.dart';
import 'local_media_path_state.dart';
import 'media_import_cache.dart';

const List<String> supportedSttAudioExtensions = [
  'wav',
  'mp3',
  'm4a',
  'aac',
  'flac',
  'ogg',
  'webm',
  'opus',
];

const int defaultSttAudioImportCacheEntryLimit = 24;

const String sttAudioImportRootDirectoryName = 'stt_audio';

/// Describes the selected STT audio file and its native bridge accessibility.
class SttAudioPathState {
  const SttAudioPathState({
    required this.path,
    required this.status,
    required this.blockReason,
    this.fileSizeBytes,
    this.readyInAppSandbox = false,
    this.willImportForNative = false,
  });

  final String path;
  final String status;
  final String? blockReason;
  final int? fileSizeBytes;
  final bool readyInAppSandbox;
  final bool willImportForNative;

  bool get ready => blockReason == null;
}

class SttAudioImportCacheCleanupResult extends MediaImportCacheCleanupResult {
  const SttAudioImportCacheCleanupResult({
    required super.totalEntries,
    required super.keptEntries,
    required super.removedEntries,
    required super.removedBytes,
  });

  factory SttAudioImportCacheCleanupResult.fromMedia(
    MediaImportCacheCleanupResult result,
  ) {
    return SttAudioImportCacheCleanupResult(
      totalEntries: result.totalEntries,
      keptEntries: result.keptEntries,
      removedEntries: result.removedEntries,
      removedBytes: result.removedBytes,
    );
  }
}

class SttAudioImportCacheSummary extends MediaImportCacheSummary {
  const SttAudioImportCacheSummary({
    required super.totalEntries,
    required super.activeEntries,
    required super.oldEntries,
    required super.totalBytes,
    required super.oldBytes,
  });

  factory SttAudioImportCacheSummary.fromMedia(
    MediaImportCacheSummary summary,
  ) {
    return SttAudioImportCacheSummary(
      totalEntries: summary.totalEntries,
      activeEntries: summary.activeEntries,
      oldEntries: summary.oldEntries,
      totalBytes: summary.totalBytes,
      oldBytes: summary.oldBytes,
    );
  }
}

class SttAudioNativeImportResult {
  const SttAudioNativeImportResult({
    required this.imported,
    required this.cleanup,
  });

  final LocalFileCopyResult imported;
  final SttAudioImportCacheCleanupResult cleanup;

  File get file => imported.file;
}

String safeImportedSttAudioDirectoryName(String sourcePath) {
  return safeImportDirectoryName(
    sourcePath,
    fallbackName: 'stt_audio',
    includeStableHash: true,
  );
}

String safeImportedSttAudioFilename(String sourcePath) {
  return safeImportFilename(sourcePath, fallbackName: 'stt_audio');
}

File importedSttAudioTarget({
  required Directory importRoot,
  required String sourcePath,
}) {
  return File(
    p.join(
      importRoot.path,
      safeImportedSttAudioDirectoryName(sourcePath),
      safeImportedSttAudioFilename(sourcePath),
    ),
  );
}

Directory sttAudioImportRootDirectory(Directory applicationSupportDirectory) {
  return Directory(
    p.join(
      applicationSupportDirectory.path,
      'aqli_edge',
      sttAudioImportRootDirectoryName,
    ),
  );
}

Future<LocalFileCopyResult> importSttAudioFileIfNeeded({
  required File source,
  required Directory importRoot,
  void Function(String message)? onLog,
}) async {
  if (isSttAudioPathInImportRoot(
    path: source.path,
    sttAudioImportRootPath: importRoot.path,
  )) {
    final bytes = await source.length();
    onLog?.call(
      'Using cached imported STT audio: ${source.path} '
      '(${formatSttAudioFileSize(bytes)})',
    );
    return LocalFileCopyResult(file: source, bytes: bytes, cached: true);
  }

  return copyLocalFileIfNeeded(
    source,
    importedSttAudioTarget(importRoot: importRoot, sourcePath: source.path),
    label: 'STT audio',
    onLog: onLog,
  );
}

Future<SttAudioNativeImportResult> prepareSttAudioFileForNative({
  required String path,
  required Directory importRoot,
  int maxEntries = defaultSttAudioImportCacheEntryLimit,
  void Function(String message)? onLog,
}) async {
  final imported = await importSttAudioFileIfNeeded(
    source: File(expandedSttAudioPath(path)),
    importRoot: importRoot,
    onLog: onLog,
  );
  final cleanup = await pruneSttAudioImportCache(
    importRoot: importRoot,
    maxEntries: maxEntries,
    preservePath: imported.file.path,
    onLog: onLog,
  );
  return SttAudioNativeImportResult(imported: imported, cleanup: cleanup);
}

Future<SttAudioImportCacheCleanupResult> initializeSttAudioImportCache({
  required Directory importRoot,
  int maxEntries = defaultSttAudioImportCacheEntryLimit,
  void Function(String message)? onLog,
}) {
  return pruneSttAudioImportCache(
    importRoot: importRoot,
    maxEntries: maxEntries,
    onLog: onLog,
  );
}

Future<SttAudioImportCacheCleanupResult> pruneSttAudioImportCache({
  required Directory importRoot,
  int maxEntries = defaultSttAudioImportCacheEntryLimit,
  String? preservePath,
  void Function(String message)? onLog,
}) async {
  final result = SttAudioImportCacheCleanupResult.fromMedia(
    await pruneMediaImportCache(
      importRoot: importRoot,
      maxEntries: maxEntries,
      preservePath: preservePath,
    ),
  );
  if (result.removedAny) {
    onLog?.call(sttAudioImportCacheCleanupLogLine(result));
  }
  return result;
}

Future<SttAudioImportCacheSummary> inspectSttAudioImportCache({
  required Directory importRoot,
  int maxEntries = 1,
  String? preservePath,
}) async {
  return SttAudioImportCacheSummary.fromMedia(
    await inspectMediaImportCache(
      importRoot: importRoot,
      maxEntries: maxEntries,
      preservePath: preservePath,
    ),
  );
}

String sttAudioImportCacheCleanupLogLine(
  SttAudioImportCacheCleanupResult result,
) {
  return 'STT audio cache cleanup removed ${result.removedEntries} '
      '${result.removedEntries == 1 ? 'entry' : 'entries'} '
      '(${formatSttAudioFileSize(result.removedBytes)})';
}

String sttAudioImportRootUnavailableLogLine(Object error) {
  return 'STT audio import root unavailable: $error';
}

String sttAudioImportCacheCleanupSummary(
  SttAudioImportCacheCleanupResult result,
) {
  if (!result.removedAny) {
    return 'STT audio cache cleanup: no old entries found';
  }
  return sttAudioImportCacheCleanupLogLine(result);
}

String sttAudioImportCacheSummaryStatus(SttAudioImportCacheSummary summary) {
  if (summary.isEmpty) {
    return 'STT audio cache: empty';
  }
  return 'STT audio cache: ${summary.activeEntries} active, '
      '${summary.oldEntries} old (${formatSttAudioFileSize(summary.totalBytes)})';
}

bool canCleanSttAudioImports(SttAudioImportCacheSummary? summary) {
  return summary == null || summary.hasOldEntries;
}

String sttAudioImportCleanupTooltip(SttAudioImportCacheSummary? summary) {
  if (summary == null) {
    return 'Clean old STT audio imports';
  }
  if (!summary.hasOldEntries) {
    return 'No old STT audio imports';
  }
  final entries = summary.oldEntries == 1 ? 'entry' : 'entries';
  return 'Clean ${summary.oldEntries} old STT audio $entries '
      '(${formatSttAudioFileSize(summary.oldBytes)})';
}

List<String> sttAudioSelectionLogLines({
  required String selectedPath,
  required String importedPath,
}) {
  return [
    'Selected STT audio: $selectedPath',
    if (importedPath != selectedPath)
      'STT audio ready in app sandbox: $importedPath',
  ];
}

String normalizedSttAudioPath(String? value) {
  return normalizedLocalFilePath(value);
}

String expandedSttAudioPath(String value, {String? homeDirectory}) {
  return expandedLocalFilePath(value, homeDirectory: homeDirectory);
}

String? activeSttAudioImportCachePreservePath(
  String audioPath, {
  String? homeDirectory,
}) {
  final activePath = expandedSttAudioPath(
    audioPath,
    homeDirectory: homeDirectory,
  );
  return activePath.isEmpty ? null : activePath;
}

SttAudioPathState sttAudioPathState({
  required RunMode runMode,
  required String audioPath,
  String? homeDirectory,
  String? sttAudioImportRootPath,
  bool Function(String path)? fileExists,
  bool Function(String path)? directoryExists,
  int? Function(String path)? fileLength,
}) {
  final validation = validateLocalMediaPath(
    requiredForRun: runMode == RunMode.stt,
    mediaPath: audioPath,
    supportedExtensions: supportedSttAudioExtensions,
    homeDirectory: homeDirectory,
    importRootPath: sttAudioImportRootPath,
    fileExists: fileExists,
    directoryExists: directoryExists,
    fileLength: fileLength,
  );

  switch (validation.issue) {
    case LocalMediaPathIssue.notRequired:
      return const SttAudioPathState(
        path: '',
        status: 'Not required',
        blockReason: null,
      );
    case LocalMediaPathIssue.noSelection:
      return const SttAudioPathState(
        path: '',
        status: 'No audio file selected',
        blockReason: 'Choose an audio file',
      );
    case LocalMediaPathIssue.unsupportedExtension:
      return SttAudioPathState(
        path: validation.path,
        status: 'Unsupported audio file type',
        blockReason: 'Choose a supported speech audio file',
      );
    case LocalMediaPathIssue.directory:
      return SttAudioPathState(
        path: validation.path,
        status: 'Audio path is a directory',
        blockReason: 'Choose an audio file',
      );
    case LocalMediaPathIssue.missingFile:
      return SttAudioPathState(
        path: validation.path,
        status: 'Audio file not found',
        blockReason: 'Audio file does not exist',
      );
    case LocalMediaPathIssue.none:
      break;
  }

  return SttAudioPathState(
    path: validation.path,
    status: _sttAudioReadyStatus(
      path: validation.path,
      sizeBytes: validation.fileSizeBytes,
      readyInAppSandbox: validation.readyInAppSandbox,
      willImportForNative: validation.willImportForNative,
    ),
    blockReason: null,
    fileSizeBytes: validation.fileSizeBytes,
    readyInAppSandbox: validation.readyInAppSandbox,
    willImportForNative: validation.willImportForNative,
  );
}

String _sttAudioReadyStatus({
  required String path,
  required int? sizeBytes,
  required bool readyInAppSandbox,
  required bool willImportForNative,
}) {
  final sizeText = sizeBytes == null
      ? ''
      : ' (${formatSttAudioFileSize(sizeBytes)})';
  final filename = '${p.basename(path)}$sizeText';
  if (readyInAppSandbox) {
    return 'Ready in app sandbox: $filename';
  }
  if (willImportForNative) {
    return 'Ready: $filename. Will import before native STT';
  }
  return 'Ready: $filename';
}

String formatSttAudioFileSize(int bytes) {
  if (bytes < 1024) {
    return '$bytes B';
  }
  final kib = bytes / 1024;
  if (kib < 1024) {
    return '${kib.toStringAsFixed(1)} KiB';
  }
  final mib = kib / 1024;
  if (mib < 1024) {
    return '${mib.toStringAsFixed(1)} MiB';
  }
  final gib = mib / 1024;
  return '${gib.toStringAsFixed(1)} GiB';
}

bool isSttAudioPathInImportRoot({
  required String path,
  required String? sttAudioImportRootPath,
}) {
  return isPathInsideDirectory(
    path: path,
    directoryPath: sttAudioImportRootPath,
  );
}
