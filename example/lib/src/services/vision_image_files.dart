import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/example_models.dart';
import '../models/model_file_helpers.dart';
import 'import_path_helpers.dart';
import 'local_file_copy.dart';
import 'local_file_path_helpers.dart';
import 'local_media_path_state.dart';
import 'media_import_cache.dart';

const List<String> supportedVisionImageExtensions = [
  'jpg',
  'jpeg',
  'png',
  'webp',
  'bmp',
  'gif',
  'heic',
  'heif',
  'tif',
  'tiff',
];

const int defaultVisionImageImportCacheEntryLimit = 48;

const String visionImageImportRootDirectoryName = 'vision_images';

/// Describes the selected Vision image and its native bridge accessibility.
class VisionImagePathState {
  const VisionImagePathState({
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

class VisionImageImportCacheCleanupResult
    extends MediaImportCacheCleanupResult {
  const VisionImageImportCacheCleanupResult({
    required super.totalEntries,
    required super.keptEntries,
    required super.removedEntries,
    required super.removedBytes,
  });

  factory VisionImageImportCacheCleanupResult.fromMedia(
    MediaImportCacheCleanupResult result,
  ) {
    return VisionImageImportCacheCleanupResult(
      totalEntries: result.totalEntries,
      keptEntries: result.keptEntries,
      removedEntries: result.removedEntries,
      removedBytes: result.removedBytes,
    );
  }
}

class VisionImageImportCacheSummary extends MediaImportCacheSummary {
  const VisionImageImportCacheSummary({
    required super.totalEntries,
    required super.activeEntries,
    required super.oldEntries,
    required super.totalBytes,
    required super.oldBytes,
  });

  factory VisionImageImportCacheSummary.fromMedia(
    MediaImportCacheSummary summary,
  ) {
    return VisionImageImportCacheSummary(
      totalEntries: summary.totalEntries,
      activeEntries: summary.activeEntries,
      oldEntries: summary.oldEntries,
      totalBytes: summary.totalBytes,
      oldBytes: summary.oldBytes,
    );
  }
}

class VisionImageNativeImportResult {
  const VisionImageNativeImportResult({
    required this.imported,
    required this.cleanup,
  });

  final LocalFileCopyResult imported;
  final VisionImageImportCacheCleanupResult cleanup;

  File get file => imported.file;
}

String safeImportedVisionImageDirectoryName(String sourcePath) {
  return safeImportDirectoryName(
    sourcePath,
    fallbackName: 'vision_image',
    includeStableHash: true,
  );
}

String safeImportedVisionImageFilename(String sourcePath) {
  return safeImportFilename(sourcePath, fallbackName: 'vision_image');
}

File importedVisionImageTarget({
  required Directory importRoot,
  required String sourcePath,
}) {
  return File(
    p.join(
      importRoot.path,
      safeImportedVisionImageDirectoryName(sourcePath),
      safeImportedVisionImageFilename(sourcePath),
    ),
  );
}

Directory visionImageImportRootDirectory(
  Directory applicationSupportDirectory,
) {
  return Directory(
    p.join(
      applicationSupportDirectory.path,
      'aqli_edge',
      visionImageImportRootDirectoryName,
    ),
  );
}

Future<LocalFileCopyResult> importVisionImageFileIfNeeded({
  required File source,
  required Directory importRoot,
  void Function(String message)? onLog,
}) async {
  if (isVisionImagePathInImportRoot(
    path: source.path,
    visionImageImportRootPath: importRoot.path,
  )) {
    final bytes = await source.length();
    onLog?.call(
      'Using cached imported Vision image: ${source.path} '
      '(${formatByteCount(bytes)})',
    );
    return LocalFileCopyResult(file: source, bytes: bytes, cached: true);
  }

  return copyLocalFileIfNeeded(
    source,
    importedVisionImageTarget(importRoot: importRoot, sourcePath: source.path),
    label: 'Vision image',
    onLog: onLog,
  );
}

Future<VisionImageNativeImportResult> prepareVisionImageFileForNative({
  required String path,
  required Directory importRoot,
  int maxEntries = defaultVisionImageImportCacheEntryLimit,
  void Function(String message)? onLog,
}) async {
  final imported = await importVisionImageFileIfNeeded(
    source: File(expandedVisionImagePath(path)),
    importRoot: importRoot,
    onLog: onLog,
  );
  final cleanup = await pruneVisionImageImportCache(
    importRoot: importRoot,
    maxEntries: maxEntries,
    preservePath: imported.file.path,
    onLog: onLog,
  );
  return VisionImageNativeImportResult(imported: imported, cleanup: cleanup);
}

Future<VisionImageImportCacheCleanupResult> initializeVisionImageImportCache({
  required Directory importRoot,
  int maxEntries = defaultVisionImageImportCacheEntryLimit,
  void Function(String message)? onLog,
}) {
  return pruneVisionImageImportCache(
    importRoot: importRoot,
    maxEntries: maxEntries,
    onLog: onLog,
  );
}

Future<VisionImageImportCacheCleanupResult> pruneVisionImageImportCache({
  required Directory importRoot,
  int maxEntries = defaultVisionImageImportCacheEntryLimit,
  String? preservePath,
  void Function(String message)? onLog,
}) async {
  final result = VisionImageImportCacheCleanupResult.fromMedia(
    await pruneMediaImportCache(
      importRoot: importRoot,
      maxEntries: maxEntries,
      preservePath: preservePath,
    ),
  );
  if (result.removedAny) {
    onLog?.call(visionImageImportCacheCleanupLogLine(result));
  }
  return result;
}

Future<VisionImageImportCacheSummary> inspectVisionImageImportCache({
  required Directory importRoot,
  int maxEntries = 1,
  String? preservePath,
}) async {
  return VisionImageImportCacheSummary.fromMedia(
    await inspectMediaImportCache(
      importRoot: importRoot,
      maxEntries: maxEntries,
      preservePath: preservePath,
    ),
  );
}

String visionImageImportCacheCleanupLogLine(
  VisionImageImportCacheCleanupResult result,
) {
  return 'Vision image cache cleanup removed ${result.removedEntries} '
      '${result.removedEntries == 1 ? 'entry' : 'entries'} '
      '(${formatByteCount(result.removedBytes)})';
}

String visionImageImportRootUnavailableLogLine(Object error) {
  return 'Vision image import root unavailable: $error';
}

String visionImageImportCacheCleanupSummary(
  VisionImageImportCacheCleanupResult result,
) {
  if (!result.removedAny) {
    return 'Vision image cache cleanup: no old entries found';
  }
  return visionImageImportCacheCleanupLogLine(result);
}

String visionImageImportCacheSummaryStatus(
  VisionImageImportCacheSummary summary,
) {
  if (summary.isEmpty) {
    return 'Vision image cache: empty';
  }
  return 'Vision image cache: ${summary.activeEntries} active, '
      '${summary.oldEntries} old (${formatByteCount(summary.totalBytes)})';
}

bool canCleanVisionImageImports(VisionImageImportCacheSummary? summary) {
  return summary == null || summary.hasOldEntries;
}

String visionImageImportCleanupTooltip(VisionImageImportCacheSummary? summary) {
  if (summary == null) {
    return 'Clean old Vision image imports';
  }
  if (!summary.hasOldEntries) {
    return 'No old Vision image imports';
  }
  final entries = summary.oldEntries == 1 ? 'entry' : 'entries';
  return 'Clean ${summary.oldEntries} old Vision image $entries '
      '(${formatByteCount(summary.oldBytes)})';
}

List<String> visionImageSelectionLogLines({
  required String selectedPath,
  required String importedPath,
}) {
  return [
    'Selected Vision image: $selectedPath',
    if (importedPath != selectedPath)
      'Vision image ready in app sandbox: $importedPath',
  ];
}

String normalizedVisionImagePath(String? value) {
  return normalizedLocalFilePath(value);
}

String expandedVisionImagePath(String value, {String? homeDirectory}) {
  return expandedLocalFilePath(value, homeDirectory: homeDirectory);
}

String? activeVisionImageImportCachePreservePath(
  String imagePath, {
  String? homeDirectory,
}) {
  final activePath = expandedVisionImagePath(
    imagePath,
    homeDirectory: homeDirectory,
  );
  return activePath.isEmpty ? null : activePath;
}

String visionPromptForRun({required String prompt, required String imagePath}) {
  final normalizedImagePath = expandedVisionImagePath(imagePath);
  final trimmedPrompt = prompt.trim();
  if (normalizedImagePath.isEmpty) {
    return trimmedPrompt;
  }
  if (trimmedPrompt.isEmpty) {
    return 'image: $normalizedImagePath';
  }
  return 'image: $normalizedImagePath\nprompt: $trimmedPrompt';
}

String visionUserChatText({required String prompt, required String imagePath}) {
  final normalizedImagePath = expandedVisionImagePath(imagePath);
  final filename = normalizedImagePath.isEmpty
      ? 'no image'
      : p.basename(normalizedImagePath);
  final trimmedPrompt = prompt.trim();
  if (trimmedPrompt.isEmpty) {
    return 'Analyze image: $filename';
  }
  return 'Analyze image: $filename\n$trimmedPrompt';
}

VisionImagePathState visionImagePathState({
  required RunMode runMode,
  required String imagePath,
  String? homeDirectory,
  String? visionImageImportRootPath,
  bool Function(String path)? fileExists,
  bool Function(String path)? directoryExists,
  int? Function(String path)? fileLength,
}) {
  final validation = validateLocalMediaPath(
    requiredForRun: runMode == RunMode.vision,
    mediaPath: imagePath,
    supportedExtensions: supportedVisionImageExtensions,
    homeDirectory: homeDirectory,
    importRootPath: visionImageImportRootPath,
    fileExists: fileExists,
    directoryExists: directoryExists,
    fileLength: fileLength,
  );

  switch (validation.issue) {
    case LocalMediaPathIssue.notRequired:
      return const VisionImagePathState(
        path: '',
        status: 'Not required',
        blockReason: null,
      );
    case LocalMediaPathIssue.noSelection:
      return const VisionImagePathState(
        path: '',
        status: 'No image selected',
        blockReason: 'Choose an image file',
      );
    case LocalMediaPathIssue.unsupportedExtension:
      return VisionImagePathState(
        path: validation.path,
        status: 'Unsupported image file type',
        blockReason: 'Choose a supported image file',
      );
    case LocalMediaPathIssue.directory:
      return VisionImagePathState(
        path: validation.path,
        status: 'Image path is a directory',
        blockReason: 'Choose an image file',
      );
    case LocalMediaPathIssue.missingFile:
      return VisionImagePathState(
        path: validation.path,
        status: 'Image file not found',
        blockReason: 'Image file does not exist',
      );
    case LocalMediaPathIssue.none:
      break;
  }

  return VisionImagePathState(
    path: validation.path,
    status: _visionImageReadyStatus(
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

String _visionImageReadyStatus({
  required String path,
  required int? sizeBytes,
  required bool readyInAppSandbox,
  required bool willImportForNative,
}) {
  final sizeText = sizeBytes == null ? '' : ' (${formatByteCount(sizeBytes)})';
  final filename = '${p.basename(path)}$sizeText';
  if (readyInAppSandbox) {
    return 'Ready in app sandbox: $filename';
  }
  if (willImportForNative) {
    return 'Ready: $filename. Will import before native Vision';
  }
  return 'Ready: $filename';
}

bool isVisionImagePathInImportRoot({
  required String path,
  required String? visionImageImportRootPath,
}) {
  return isPathInsideDirectory(
    path: path,
    directoryPath: visionImageImportRootPath,
  );
}
