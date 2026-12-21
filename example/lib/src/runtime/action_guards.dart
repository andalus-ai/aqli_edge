String? modelLifecycleBusyReason({
  required bool importingLocalModel,
  required bool probingModel,
  required bool warmingModel,
}) {
  if (importingLocalModel) {
    return 'local model import is still running';
  }
  if (probingModel) {
    return 'model check is still running';
  }
  if (warmingModel) {
    return 'model warm-up is still running';
  }
  return null;
}

String? remoteDownloadBusyReason({
  required bool downloading,
  required bool pickingDownloadDirectory,
}) {
  if (downloading) {
    return 'model download is still running';
  }
  if (pickingDownloadDirectory) {
    return 'download directory picker is already open';
  }
  return null;
}

String ignoredActionLogLine({required String action, required String reason}) {
  return '$action ignored: $reason';
}
