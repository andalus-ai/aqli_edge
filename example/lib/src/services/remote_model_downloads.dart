import 'dart:io';

import 'package:aqli_edge/aqli_edge.dart';
import 'package:path/path.dart' as p;

import '../models/model_file_helpers.dart';
import 'hugging_face_model_client.dart';
import 'kaggle_models.dart';
import 'remote_model_manifest.dart';
import 'status_messages.dart';

class RemoteModelDownloadProgress {
  const RemoteModelDownloadProgress({
    required this.completedFiles,
    required this.fileCount,
    required this.filename,
    this.skipped = false,
  });

  final double completedFiles;
  final int fileCount;
  final String filename;
  final bool skipped;
}

class HuggingFaceMobileModelDownloadResult {
  const HuggingFaceMobileModelDownloadResult({
    required this.primaryModel,
    this.manifest,
  });

  final File primaryModel;
  final RemoteModelManifestWriteResult? manifest;
}

class KaggleMobileModelDownloadResult {
  const KaggleMobileModelDownloadResult({
    required this.targetFile,
    required this.wholeModelArchive,
    this.primaryModel,
    this.manifest,
  });

  final File targetFile;
  final bool wholeModelArchive;
  final File? primaryModel;
  final RemoteModelManifestWriteResult? manifest;

  bool get hasPrimaryModel => primaryModel != null;
}

class RemoteModelDownloadStartPresentation {
  const RemoteModelDownloadStartPresentation({
    required this.status,
    required this.logLine,
  });

  final String status;
  final String logLine;
}

class RemoteModelDownloadCompletionPresentation {
  const RemoteModelDownloadCompletionPresentation({
    required this.status,
    required this.logLine,
    this.primaryModel,
  });

  final String status;
  final String logLine;
  final File? primaryModel;
}

class RemoteModelDownloadFailurePresentation {
  const RemoteModelDownloadFailurePresentation({
    required this.status,
    required this.logLine,
  });

  final String status;
  final String logLine;
}

typedef RemoteModelDownloadProgressCallback =
    void Function(RemoteModelDownloadProgress progress);
typedef RemoteModelDownloadLogCallback = void Function(String message);

Future<HuggingFaceMobileModelDownloadResult> downloadHuggingFaceMobileModel({
  required HuggingFaceModelClient client,
  required String repository,
  required String token,
  required Directory targetDir,
  required AqliEdgeModelFormat format,
  RemoteModelDownloadProgressCallback? onProgress,
  RemoteModelDownloadLogCallback? onLog,
}) async {
  final files = await client.fetchFiles(repository: repository, token: token);
  if (files.isEmpty) {
    throw StateError('Repository has no downloadable files');
  }

  final preferredExtensions = mobileModelExtensionsForFormat(format);
  final plan = mobileRepositoryDownloadPlan(
    files,
    preferredExtensions: preferredExtensions,
  );
  if (!plan.hasModelArtifacts) {
    throw StateError(
      unsupportedMobileModelDownloadMessageForExtensions(preferredExtensions),
    );
  }
  for (final line in mobileRepositoryDownloadPlanLogLines(
    repositoryFileCount: files.length,
    plan: plan,
  )) {
    onLog?.call(line);
  }

  await targetDir.create(recursive: true);
  for (var index = 0; index < plan.files.length; index++) {
    final filename = plan.files[index];
    final target = File(p.join(targetDir.path, filename));
    final result = await client.downloadFile(
      repository: repository,
      filename: filename,
      target: target,
      fileIndex: index,
      fileCount: plan.files.length,
      token: token,
      onProgress: (progress) {
        onProgress?.call(
          RemoteModelDownloadProgress(
            completedFiles: progress.completedFiles,
            fileCount: progress.fileCount,
            filename: progress.filename,
            skipped: progress.skipped,
          ),
        );
      },
      onLog: onLog,
    );
    onLog?.call(
      huggingFaceDownloadResultLogLine(filename: filename, result: result),
    );
  }

  final primary = await findPrimaryMobileModelFile(
    targetDir,
    preferredExtensions: preferredExtensions,
  );
  if (primary == null) {
    throw StateError('Downloaded files did not include a mobile model');
  }

  final manifest = await _writeRemoteModelManifestForDownload(
    rootDir: targetDir,
    selectedModel: primary,
    provider: 'huggingFace',
    sourceId: repository,
    format: format,
    onLog: onLog,
  );
  return HuggingFaceMobileModelDownloadResult(
    primaryModel: primary,
    manifest: manifest,
  );
}

Future<KaggleMobileModelDownloadResult> downloadKaggleMobileModel({
  required KaggleModelClient client,
  required String handle,
  required String filePath,
  required String credentials,
  required Directory targetDir,
  required AqliEdgeModelFormat format,
  RemoteModelDownloadProgressCallback? onProgress,
  RemoteModelDownloadLogCallback? onLog,
}) async {
  final wholeModelArchive = filePath.trim().isEmpty;
  final targetFilename = kaggleDownloadTargetFilename(
    handle: handle,
    filePath: filePath,
  );
  final target = File(p.join(targetDir.path, targetFilename));
  final result = await client.downloadModel(
    handle: handle,
    filePath: filePath,
    target: target,
    credentials: credentials,
    onProgress: (completedFiles, fileCount, filename) {
      onProgress?.call(
        RemoteModelDownloadProgress(
          completedFiles: completedFiles,
          fileCount: fileCount,
          filename: filename,
        ),
      );
    },
    onLog: onLog,
  );
  onLog?.call(
    kaggleDownloadResultLogLine(filename: targetFilename, result: result),
  );

  if (wholeModelArchive && isKaggleArchiveFilename(targetFilename)) {
    final extraction = await extractKaggleModelArchive(
      archive: target,
      targetDir: targetDir,
      onLog: onLog,
    );
    for (final line in kaggleArchiveExtractionLogLines(extraction)) {
      onLog?.call(line);
    }
  }

  final preferredExtensions = mobileModelExtensionsForFormat(format);
  final primary = await findPrimaryMobileModelFile(
    targetDir,
    preferredExtensions: preferredExtensions,
  );
  final manifest = primary == null
      ? null
      : await _writeRemoteModelManifestForDownload(
          rootDir: targetDir,
          selectedModel: primary,
          provider: 'kaggle',
          sourceId: handle,
          format: format,
          onLog: onLog,
        );

  return KaggleMobileModelDownloadResult(
    targetFile: target,
    wholeModelArchive: wholeModelArchive,
    primaryModel: primary,
    manifest: manifest,
  );
}

String huggingFaceMobileModelReadyLogLine(
  HuggingFaceMobileModelDownloadResult result,
) {
  return 'Hugging Face model ready: ${result.primaryModel.path}';
}

RemoteModelDownloadStartPresentation huggingFaceMobileModelDownloadStart(
  String repository,
) {
  return RemoteModelDownloadStartPresentation(
    status: 'Fetching metadata',
    logLine: 'Fetching Hugging Face metadata: $repository',
  );
}

RemoteModelDownloadCompletionPresentation
huggingFaceMobileModelDownloadCompletion(
  HuggingFaceMobileModelDownloadResult result,
) {
  return RemoteModelDownloadCompletionPresentation(
    status: 'Ready',
    logLine: huggingFaceMobileModelReadyLogLine(result),
    primaryModel: result.primaryModel,
  );
}

RemoteModelDownloadFailurePresentation huggingFaceMobileModelDownloadFailure(
  Object error, {
  required String modelId,
}) {
  return RemoteModelDownloadFailurePresentation(
    status: downloadStatusForError(error),
    logLine:
        'Hugging Face download failed: '
        '${friendlyDownloadError(error, modelId: modelId)}',
  );
}

RemoteModelDownloadStartPresentation kaggleMobileModelDownloadStart(
  String handle,
) {
  return RemoteModelDownloadStartPresentation(
    status: 'Downloading Kaggle model',
    logLine: 'Downloading Kaggle model: $handle',
  );
}

String kaggleMobileModelCompletionStatus(
  KaggleMobileModelDownloadResult result,
) {
  if (result.hasPrimaryModel) {
    return 'Ready';
  }
  return result.wholeModelArchive
      ? 'Archive downloaded'
      : 'Downloaded; no mobile model file';
}

String kaggleMobileModelCompletionLogLine(
  KaggleMobileModelDownloadResult result,
) {
  final primary = result.primaryModel;
  if (primary != null) {
    return 'Kaggle model ready: ${primary.path}';
  }
  return result.wholeModelArchive
      ? 'Kaggle archive ready: ${result.targetFile.path}'
      : 'Kaggle file downloaded but no selected-format model was found';
}

RemoteModelDownloadCompletionPresentation kaggleMobileModelDownloadCompletion(
  KaggleMobileModelDownloadResult result,
) {
  return RemoteModelDownloadCompletionPresentation(
    status: kaggleMobileModelCompletionStatus(result),
    logLine: kaggleMobileModelCompletionLogLine(result),
    primaryModel: result.primaryModel,
  );
}

RemoteModelDownloadFailurePresentation kaggleMobileModelDownloadFailure(
  Object error, {
  required String handle,
}) {
  return RemoteModelDownloadFailurePresentation(
    status: kaggleDownloadStatusForError(error),
    logLine:
        'Kaggle download failed: '
        '${friendlyKaggleDownloadError(error, handle: handle)}',
  );
}

Future<RemoteModelManifestWriteResult?> _writeRemoteModelManifestForDownload({
  required Directory rootDir,
  required File selectedModel,
  required String provider,
  required String sourceId,
  required AqliEdgeModelFormat format,
  RemoteModelDownloadLogCallback? onLog,
}) async {
  try {
    final result = await writeRemoteModelManifest(
      rootDir: rootDir,
      selectedModel: selectedModel,
      provider: provider,
      sourceId: sourceId,
      format: format,
    );
    onLog?.call(remoteModelManifestLogLine(result));
    return result;
  } catch (error) {
    onLog?.call('Model manifest write skipped: $error');
    return null;
  }
}
