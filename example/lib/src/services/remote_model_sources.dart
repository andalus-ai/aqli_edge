import 'dart:io';

import 'package:aqli_edge/aqli_edge.dart';
import 'package:path/path.dart' as p;

import '../models/example_models.dart';
import 'download_directories.dart';
import 'kaggle_models.dart';

const String remoteModelLocalSourceStatus = 'Local source';
const String remoteModelCachePendingStatus = 'Cache check pending';
const String remoteModelCacheCheckingStatus = 'Checking cache';
const String remoteModelNoCachedStatus = 'No cached model';

class RemoteModelSourceIdentity {
  const RemoteModelSourceIdentity({
    required this.source,
    required this.provider,
    required this.sourceId,
  });

  final ModelSource source;
  final String provider;
  final String sourceId;
}

class RemoteModelCacheMissPresentation {
  const RemoteModelCacheMissPresentation({
    required this.status,
    required this.logLine,
  });

  final String status;
  final String logLine;
}

String remoteModelScheduledCacheStatus(ModelSource source) {
  return source.isRemote
      ? remoteModelCachePendingStatus
      : remoteModelLocalSourceStatus;
}

String remoteModelCacheSearchLogLine(ModelSource source) {
  return 'Looking for cached ${source.label} model';
}

String remoteModelCacheRefreshLogLine(ModelSource source) {
  return 'Refreshing ${source.label} cache status with folder scan';
}

String remoteModelCacheStatusLogLine(String status) {
  return 'Remote cache status: $status';
}

RemoteModelCacheMissPresentation remoteModelCacheMissPresentation({
  required ModelSource source,
  required String sourceId,
  required AqliEdgeModelFormat format,
}) {
  return RemoteModelCacheMissPresentation(
    status: remoteModelNoCachedStatus,
    logLine:
        'No cached ${source.label} model found for '
        '$sourceId (${format.value})',
  );
}

RemoteModelSourceIdentity? remoteModelSourceIdentity({
  required ModelSource source,
  required String huggingFaceModelId,
  required String kaggleHandle,
}) {
  if (!source.isRemote) {
    return null;
  }
  return RemoteModelSourceIdentity(
    source: source,
    provider: remoteModelProviderId(source),
    sourceId: remoteModelSourceId(
      source: source,
      huggingFaceModelId: huggingFaceModelId,
      kaggleHandle: kaggleHandle,
    ),
  );
}

String remoteModelProviderId(ModelSource source) {
  return switch (source) {
    ModelSource.huggingFace => 'huggingFace',
    ModelSource.kaggle => 'kaggle',
    ModelSource.local => 'local',
  };
}

String remoteModelSourceId({
  required ModelSource source,
  required String huggingFaceModelId,
  required String kaggleHandle,
}) {
  return switch (source) {
    ModelSource.huggingFace => huggingFaceModelId,
    ModelSource.kaggle => kaggleHandle,
    ModelSource.local => '',
  };
}

Directory remoteModelTargetDirectory({
  required Directory applicationSupportDirectory,
  required ModelSource source,
  required String huggingFaceModelId,
  required String kaggleHandle,
  required String typedDownloadDirectory,
  required String? selectedDownloadDirectory,
}) {
  final selected = explicitDownloadDirectory(
    typedPath: typedDownloadDirectory,
    selectedPath: selectedDownloadDirectory,
  );
  if (selected != null) {
    return selected;
  }
  return defaultRemoteModelTargetDirectory(
    applicationSupportDirectory: applicationSupportDirectory,
    source: source,
    huggingFaceModelId: huggingFaceModelId,
    kaggleHandle: kaggleHandle,
  );
}

Directory defaultRemoteModelTargetDirectory({
  required Directory applicationSupportDirectory,
  required ModelSource source,
  required String huggingFaceModelId,
  required String kaggleHandle,
}) {
  return switch (source) {
    ModelSource.kaggle => Directory(
      p.join(
        applicationSupportDirectory.path,
        'aqli_edge',
        'models',
        'kaggle',
        kaggleModelCacheDirectoryName(kaggleHandle),
      ),
    ),
    ModelSource.huggingFace || ModelSource.local => Directory(
      p.join(
        applicationSupportDirectory.path,
        'aqli_edge',
        'models',
        huggingFaceCacheDirectoryName(huggingFaceModelId),
      ),
    ),
  };
}
