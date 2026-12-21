const String mediaCacheDiagnosticsHeader = 'Aqli Edge media cache diagnostics';
const String mediaCacheDiagnosticsSectionTitle = 'Media cache diagnostics';

class MediaCacheDiagnosticsFieldSet {
  const MediaCacheDiagnosticsFieldSet({
    required this.title,
    required this.path,
    required this.cacheStatus,
    required this.canClean,
    required this.cleanup,
    required this.cleaning,
  });

  final String title;
  final String path;
  final String cacheStatus;
  final String canClean;
  final String cleanup;
  final String cleaning;
}

const MediaCacheDiagnosticsFieldSet sttAudioMediaCacheFields =
    MediaCacheDiagnosticsFieldSet(
      title: 'STT audio cache',
      path: 'sttAudioPath',
      cacheStatus: 'sttAudioCacheStatus',
      canClean: 'sttAudioCanClean',
      cleanup: 'sttAudioCleanup',
      cleaning: 'sttAudioCleaning',
    );

const MediaCacheDiagnosticsFieldSet visionImageMediaCacheFields =
    MediaCacheDiagnosticsFieldSet(
      title: 'Vision image cache',
      path: 'visionImagePath',
      cacheStatus: 'visionImageCacheStatus',
      canClean: 'visionImageCanClean',
      cleanup: 'visionImageCleanup',
      cleaning: 'visionImageCleaning',
    );

const MediaCacheDiagnosticsFieldSet ttsPlaybackMediaCacheFields =
    MediaCacheDiagnosticsFieldSet(
      title: 'TTS playback cache',
      path: 'ttsPlaybackAudioPath',
      cacheStatus: 'ttsPlaybackCacheStatus',
      canClean: 'ttsPlaybackCanClean',
      cleanup: 'ttsPlaybackCleanup',
      cleaning: 'ttsPlaybackCleaning',
    );

const List<MediaCacheDiagnosticsFieldSet> mediaCacheDiagnosticsFieldSets = [
  sttAudioMediaCacheFields,
  visionImageMediaCacheFields,
  ttsPlaybackMediaCacheFields,
];

class MediaCacheDiagnosticsEntry {
  const MediaCacheDiagnosticsEntry({
    required this.fields,
    required this.path,
    required this.cacheStatus,
    required this.canClean,
    required this.cleanup,
    required this.cleaning,
  });

  const MediaCacheDiagnosticsEntry.sttAudio({
    required String path,
    required String cacheStatus,
    required bool canClean,
    required String cleanup,
    required bool cleaning,
  }) : this(
         fields: sttAudioMediaCacheFields,
         path: path,
         cacheStatus: cacheStatus,
         canClean: canClean,
         cleanup: cleanup,
         cleaning: cleaning,
       );

  const MediaCacheDiagnosticsEntry.visionImage({
    required String path,
    required String cacheStatus,
    required bool canClean,
    required String cleanup,
    required bool cleaning,
  }) : this(
         fields: visionImageMediaCacheFields,
         path: path,
         cacheStatus: cacheStatus,
         canClean: canClean,
         cleanup: cleanup,
         cleaning: cleaning,
       );

  const MediaCacheDiagnosticsEntry.ttsPlayback({
    required String path,
    required String cacheStatus,
    required bool canClean,
    required String cleanup,
    required bool cleaning,
  }) : this(
         fields: ttsPlaybackMediaCacheFields,
         path: path,
         cacheStatus: cacheStatus,
         canClean: canClean,
         cleanup: cleanup,
         cleaning: cleaning,
       );

  final MediaCacheDiagnosticsFieldSet fields;
  final String path;
  final String cacheStatus;
  final bool canClean;
  final String cleanup;
  final bool cleaning;

  Iterable<String> get lines sync* {
    yield _diagnosticLine(fields.path, path);
    yield _diagnosticLine(fields.cacheStatus, cacheStatus);
    yield _diagnosticLine(fields.canClean, canClean);
    yield _diagnosticLine(fields.cleanup, cleanup);
    yield _diagnosticLine(fields.cleaning, cleaning);
  }
}

class MediaCacheDiagnosticsSnapshot {
  MediaCacheDiagnosticsSnapshot({
    required Iterable<MediaCacheDiagnosticsEntry> entries,
    this.generatedAt,
  }) : entries = List.unmodifiable(entries);

  final List<MediaCacheDiagnosticsEntry> entries;
  final DateTime? generatedAt;
}

String exportMediaCacheDiagnostics({
  required String sttAudioPath,
  required String sttAudioImportCacheStatus,
  required bool canCleanSttAudioImports,
  required String sttAudioImportCleanupTooltip,
  required bool cleaningSttAudioImports,
  required String visionImagePath,
  required String visionImageImportCacheStatus,
  required bool canCleanVisionImageImports,
  required String visionImageImportCleanupTooltip,
  required bool cleaningVisionImageImports,
  required String ttsPlaybackAudioPath,
  required String ttsPlaybackAudioCacheStatus,
  required bool canCleanTtsAudioOutputs,
  required String ttsPlaybackAudioCleanupTooltip,
  required bool cleaningTtsAudioOutputs,
  DateTime? generatedAt,
}) {
  return exportMediaCacheDiagnosticsSnapshot(
    MediaCacheDiagnosticsSnapshot(
      generatedAt: generatedAt,
      entries: [
        MediaCacheDiagnosticsEntry.sttAudio(
          path: sttAudioPath,
          cacheStatus: sttAudioImportCacheStatus,
          canClean: canCleanSttAudioImports,
          cleanup: sttAudioImportCleanupTooltip,
          cleaning: cleaningSttAudioImports,
        ),
        MediaCacheDiagnosticsEntry.visionImage(
          path: visionImagePath,
          cacheStatus: visionImageImportCacheStatus,
          canClean: canCleanVisionImageImports,
          cleanup: visionImageImportCleanupTooltip,
          cleaning: cleaningVisionImageImports,
        ),
        MediaCacheDiagnosticsEntry.ttsPlayback(
          path: ttsPlaybackAudioPath,
          cacheStatus: ttsPlaybackAudioCacheStatus,
          canClean: canCleanTtsAudioOutputs,
          cleanup: ttsPlaybackAudioCleanupTooltip,
          cleaning: cleaningTtsAudioOutputs,
        ),
      ],
    ),
  );
}

String exportMediaCacheDiagnosticsSnapshot(
  MediaCacheDiagnosticsSnapshot snapshot,
) {
  return [
    mediaCacheDiagnosticsHeader,
    'generatedAt: ${(snapshot.generatedAt ?? DateTime.now()).toIso8601String()}',
    for (final entry in snapshot.entries) ...entry.lines,
  ].join('\n');
}

String _diagnosticLine(String field, Object? value) {
  return '$field: ${_valueOrNone(value)}';
}

String _valueOrNone(Object? value) {
  final trimmed = value?.toString().trim();
  return trimmed == null || trimmed.isEmpty ? 'none' : trimmed;
}
