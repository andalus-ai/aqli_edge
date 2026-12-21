import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/services/media_cache_diagnostics.dart';

void main() {
  test('defines reusable field sets for preview parsing', () {
    expect(mediaCacheDiagnosticsFieldSets.map((fields) => fields.title), [
      'STT audio cache',
      'Vision image cache',
      'TTS playback cache',
    ]);
    expect(mediaCacheDiagnosticsFieldSets.map((fields) => fields.path), [
      'sttAudioPath',
      'visionImagePath',
      'ttsPlaybackAudioPath',
    ]);
    expect(mediaCacheDiagnosticsFieldSets.map((fields) => fields.cacheStatus), [
      'sttAudioCacheStatus',
      'visionImageCacheStatus',
      'ttsPlaybackCacheStatus',
    ]);
    expect(mediaCacheDiagnosticsFieldSets.map((fields) => fields.canClean), [
      'sttAudioCanClean',
      'visionImageCanClean',
      'ttsPlaybackCanClean',
    ]);
    expect(mediaCacheDiagnosticsFieldSets.map((fields) => fields.cleanup), [
      'sttAudioCleanup',
      'visionImageCleanup',
      'ttsPlaybackCleanup',
    ]);
    expect(mediaCacheDiagnosticsFieldSets.map((fields) => fields.cleaning), [
      'sttAudioCleaning',
      'visionImageCleaning',
      'ttsPlaybackCleaning',
    ]);
  });

  test('exports media cache diagnostics with cleanup readiness', () {
    final diagnostics = exportMediaCacheDiagnostics(
      sttAudioPath: '/tmp/audio.wav',
      sttAudioImportCacheStatus: 'STT audio cache: 1 active, 2 old (12 B)',
      canCleanSttAudioImports: true,
      sttAudioImportCleanupTooltip: 'Clean 2 old STT audio entries (8 B)',
      cleaningSttAudioImports: false,
      visionImagePath: '/tmp/cup.png',
      visionImageImportCacheStatus: 'Vision image cache: 1 active, 0 old (4 B)',
      canCleanVisionImageImports: false,
      visionImageImportCleanupTooltip: 'No old Vision image imports',
      cleaningVisionImageImports: true,
      ttsPlaybackAudioPath: '/tmp/aqli-edge-tts-1.wav',
      ttsPlaybackAudioCacheStatus: 'TTS playback cache: 1 active, 1 old (16 B)',
      canCleanTtsAudioOutputs: true,
      ttsPlaybackAudioCleanupTooltip: 'Clean 1 old TTS playback file (8 B)',
      cleaningTtsAudioOutputs: false,
      generatedAt: DateTime.utc(2026, 6, 2, 3, 4, 5),
    );

    expect(diagnostics, contains('Aqli Edge media cache diagnostics'));
    expect(diagnostics, contains('generatedAt: 2026-06-02T03:04:05.000Z'));
    expect(diagnostics, contains('sttAudioPath: /tmp/audio.wav'));
    expect(
      diagnostics,
      contains('sttAudioCacheStatus: STT audio cache: 1 active, 2 old (12 B)'),
    );
    expect(diagnostics, contains('sttAudioCanClean: true'));
    expect(
      diagnostics,
      contains('sttAudioCleanup: Clean 2 old STT audio entries (8 B)'),
    );
    expect(diagnostics, contains('visionImageCanClean: false'));
    expect(
      diagnostics,
      contains('visionImageCleanup: No old Vision image imports'),
    );
    expect(
      diagnostics,
      contains('ttsPlaybackAudioPath: /tmp/aqli-edge-tts-1.wav'),
    );
    expect(
      diagnostics,
      contains('ttsPlaybackCleanup: Clean 1 old TTS playback file (8 B)'),
    );
  });

  test('typed entry constructors use default media cache field sets', () {
    const entries = [
      MediaCacheDiagnosticsEntry.sttAudio(
        path: '/tmp/audio.wav',
        cacheStatus: 'audio ready',
        canClean: true,
        cleanup: 'clean audio',
        cleaning: false,
      ),
      MediaCacheDiagnosticsEntry.visionImage(
        path: '/tmp/image.png',
        cacheStatus: 'image ready',
        canClean: false,
        cleanup: 'clean image',
        cleaning: true,
      ),
      MediaCacheDiagnosticsEntry.ttsPlayback(
        path: '/tmp/audio-out.wav',
        cacheStatus: 'tts ready',
        canClean: true,
        cleanup: 'clean tts',
        cleaning: false,
      ),
    ];

    expect(entries[0].fields, same(sttAudioMediaCacheFields));
    expect(entries[1].fields, same(visionImageMediaCacheFields));
    expect(entries[2].fields, same(ttsPlaybackMediaCacheFields));
    expect(entries[0].lines, contains('sttAudioPath: /tmp/audio.wav'));
    expect(entries[1].lines, contains('visionImageCleaning: true'));
    expect(entries[2].lines, contains('ttsPlaybackCanClean: true'));
  });

  test('exports typed media cache diagnostic snapshots', () {
    final diagnostics = exportMediaCacheDiagnosticsSnapshot(
      MediaCacheDiagnosticsSnapshot(
        generatedAt: DateTime.utc(2026, 6, 2, 4, 5, 6),
        entries: const [
          MediaCacheDiagnosticsEntry(
            fields: sttAudioMediaCacheFields,
            path: '/tmp/audio.wav',
            cacheStatus: 'STT audio cache: 1 active, 0 old (4 B)',
            canClean: false,
            cleanup: 'No old STT audio imports',
            cleaning: false,
          ),
        ],
      ),
    );

    expect(diagnostics, contains('generatedAt: 2026-06-02T04:05:06.000Z'));
    expect(diagnostics, contains('sttAudioPath: /tmp/audio.wav'));
    expect(
      diagnostics,
      contains('sttAudioCacheStatus: STT audio cache: 1 active, 0 old (4 B)'),
    );
    expect(diagnostics, contains('sttAudioCanClean: false'));
    expect(diagnostics, contains('sttAudioCleanup: No old STT audio imports'));
    expect(diagnostics, contains('sttAudioCleaning: false'));
    expect(diagnostics, isNot(contains('visionImagePath:')));
  });

  test('snapshots keep an immutable copy of entries', () {
    final sourceEntries = [
      const MediaCacheDiagnosticsEntry.sttAudio(
        path: '/tmp/audio.wav',
        cacheStatus: 'audio ready',
        canClean: false,
        cleanup: 'No old STT audio imports',
        cleaning: false,
      ),
    ];
    final snapshot = MediaCacheDiagnosticsSnapshot(entries: sourceEntries);

    sourceEntries.add(
      const MediaCacheDiagnosticsEntry.visionImage(
        path: '/tmp/image.png',
        cacheStatus: 'image ready',
        canClean: false,
        cleanup: 'No old Vision image imports',
        cleaning: false,
      ),
    );

    expect(snapshot.entries, hasLength(1));
    expect(
      () => snapshot.entries.add(
        const MediaCacheDiagnosticsEntry.ttsPlayback(
          path: '/tmp/audio-out.wav',
          cacheStatus: 'tts ready',
          canClean: false,
          cleanup: 'No old TTS playback audio',
          cleaning: false,
        ),
      ),
      throwsUnsupportedError,
    );
  });

  test('exports empty media paths as none', () {
    final diagnostics = exportMediaCacheDiagnostics(
      sttAudioPath: '',
      sttAudioImportCacheStatus: '',
      canCleanSttAudioImports: false,
      sttAudioImportCleanupTooltip: '',
      cleaningSttAudioImports: false,
      visionImagePath: '',
      visionImageImportCacheStatus: '',
      canCleanVisionImageImports: false,
      visionImageImportCleanupTooltip: '',
      cleaningVisionImageImports: false,
      ttsPlaybackAudioPath: '',
      ttsPlaybackAudioCacheStatus: '',
      canCleanTtsAudioOutputs: false,
      ttsPlaybackAudioCleanupTooltip: '',
      cleaningTtsAudioOutputs: false,
      generatedAt: DateTime.utc(2026, 6, 2, 3),
    );

    expect(diagnostics, contains('sttAudioPath: none'));
    expect(diagnostics, contains('sttAudioCacheStatus: none'));
    expect(diagnostics, contains('visionImagePath: none'));
    expect(diagnostics, contains('ttsPlaybackAudioPath: none'));
  });
}
