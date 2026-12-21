import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/services/support_bundle_preview_media_cache.dart';

void main() {
  group('support bundle preview media cache', () {
    test('hides empty cache items', () {
      const item = SupportBundlePreviewMediaCacheItem(title: 'STT audio cache');

      expect(item.label, isNull);
    });

    test('formats running and available cleanup labels', () {
      const running = SupportBundlePreviewMediaCacheItem(
        title: 'TTS playback cache',
        status: 'TTS playback cache: empty',
        cleaning: true,
      );
      const available = SupportBundlePreviewMediaCacheItem(
        title: 'STT audio cache',
        status: '1 active, 2 old (12 B)',
        canClean: true,
        cleanup: 'Clean 2 old STT audio entries (8 B)',
        cleaning: false,
      );

      expect(running.label, 'TTS playback cache: empty; cleanup running');
      expect(
        available.label,
        'STT audio cache: 1 active, 2 old (12 B); '
        'cleanup available: Clean 2 old STT audio entries (8 B)',
      );
    });

    test('formats idle and unchecked cleanup labels', () {
      const idle = SupportBundlePreviewMediaCacheItem(
        title: 'Vision image cache',
        status: 'Vision image cache: 1 active, 0 old (4 B)',
        canClean: false,
        cleanup: 'No old Vision image imports',
      );
      const unchecked = SupportBundlePreviewMediaCacheItem(
        title: 'Vision image cache',
        status: 'imported entries available',
      );

      expect(
        idle.label,
        'Vision image cache: 1 active, 0 old (4 B); '
        'cleanup idle: No old Vision image imports',
      );
      expect(
        unchecked.label,
        'Vision image cache: imported entries available; cleanup unchecked',
      );
    });
  });
}
