import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../models/model_file_helpers.dart';
import '../models/model_uri.dart' as model_uri;

const String unsupportedMobileModelDownloadMessage =
    'Repository has no supported mobile model file';
const String unknownPlatformVersionStatus = 'Unknown';
const String idleStatus = 'Idle';
const String uncheckedStatus = 'Unchecked';
const String readyStatus = 'Ready';

String unsupportedMobileModelDownloadMessageForExtensions(
  Iterable<String> extensions,
) {
  final accepted = extensions
      .map((extension) => extension.trim())
      .where((extension) => extension.isNotEmpty);
  if (accepted.isEmpty) {
    return unsupportedMobileModelDownloadMessage;
  }
  return '$unsupportedMobileModelDownloadMessage. '
      'Selected format accepts: ${accepted.join(', ')}';
}

class DownloadProgressState {
  const DownloadProgressState({required this.progress, required this.status});

  final double progress;
  final String status;
}

String requestErrorMessage(Object error) {
  if (error is PlatformException) {
    final message = error.message?.trim();
    if (message != null && message.isNotEmpty) {
      return '${error.code}: $message';
    }
    return error.code;
  }
  return error.toString();
}

String downloadStatusForError(
  Object error, {
  String authenticationLabel = 'Hugging Face access token',
}) {
  final message = error.toString().toLowerCase();
  if (_needsRemoteAuthentication(message)) {
    return 'Needs $authenticationLabel';
  }
  if (_isUnsupportedMobileModelDownload(message)) {
    return 'No mobile model file';
  }
  if (message.contains('403')) {
    return 'Access denied';
  }
  return 'Failed';
}

String friendlyDownloadError(
  Object error, {
  required String modelId,
  String authenticationLabel = 'a Hugging Face token',
}) {
  final raw = error.toString();
  if (_needsRemoteAuthentication(raw.toLowerCase())) {
    return '$raw. Paste $authenticationLabel that can access $modelId.';
  }
  if (_isUnsupportedMobileModelDownload(raw.toLowerCase())) {
    if (raw.toLowerCase().contains('selected format accepts:')) {
      return raw;
    }
    return '$raw. Choose a repository that contains one of: '
        '${preferredMobileModelExtensions.join(', ')}.';
  }
  return raw;
}

DownloadProgressState? downloadProgressState({
  required double completedFiles,
  required int fileCount,
  required String filename,
  bool skipped = false,
}) {
  if (fileCount <= 0) {
    return null;
  }
  return DownloadProgressState(
    progress: (completedFiles / fileCount).clamp(0.0, 1.0).toDouble(),
    status: skipped ? 'Using cached $filename' : 'Downloading $filename',
  );
}

bool isMemoryModelPath(String? path) {
  return model_uri.isMemoryModelPath(path);
}

bool shouldImportExternalModelPath(String resolved) {
  if (isMemoryModelPath(resolved)) {
    return false;
  }
  final parts = p.split(p.normalize(resolved).toLowerCase());
  for (var index = 0; index < parts.length - 1; index++) {
    if (parts[index] == '.aqli' && parts[index + 1] == 'models') {
      return true;
    }
  }
  return false;
}

bool shouldRequestReadAccessForModelPath(String resolved, Object error) {
  return shouldImportExternalModelPath(resolved) &&
      isFileAccessPermissionError(error);
}

bool isFileAccessPermissionError(Object error) {
  final message = error.toString().toLowerCase();
  return message.contains('operation not permitted') ||
      message.contains('permission denied') ||
      message.contains('errno = 1') ||
      message.contains('errno = 13') ||
      message.contains('pathaccessexception');
}

bool _needsRemoteAuthentication(String lowerMessage) {
  return lowerMessage.contains('401') ||
      lowerMessage.contains('restricted') ||
      lowerMessage.contains('authenticated');
}

bool _isUnsupportedMobileModelDownload(String lowerMessage) {
  return lowerMessage.contains(
    unsupportedMobileModelDownloadMessage.toLowerCase(),
  );
}
