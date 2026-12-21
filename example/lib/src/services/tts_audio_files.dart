import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/example_models.dart';
import 'file_picker_type_groups.dart';

const String missingTtsAudioMessage =
    'No audio file was produced. Select a TTS-capable model '
    '(for example an ONNX TTS model) and keep an output path set.';
const String ttsPlaybackAudioPrefix = 'aqli-edge-tts-';
const int defaultTtsPlaybackAudioCacheEntryLimit = 12;

enum TtsAudioActionKind { missing, saved, play }

class TtsAudioAction {
  const TtsAudioAction({
    required this.kind,
    required this.logLine,
    this.audioPath,
    this.errorMessage,
  });

  final TtsAudioActionKind kind;
  final String logLine;
  final String? audioPath;
  final String? errorMessage;

  bool get shouldPlay => kind == TtsAudioActionKind.play && audioPath != null;

  bool get shouldShowError => kind == TtsAudioActionKind.missing;
}

class TtsPlaybackAudioCleanupResult {
  const TtsPlaybackAudioCleanupResult({
    required this.totalEntries,
    required this.keptEntries,
    required this.removedEntries,
    required this.removedBytes,
  });

  final int totalEntries;
  final int keptEntries;
  final int removedEntries;
  final int removedBytes;

  bool get removedAny => removedEntries > 0;
}

class TtsPlaybackAudioCacheSummary {
  const TtsPlaybackAudioCacheSummary({
    required this.totalEntries,
    required this.activeEntries,
    required this.oldEntries,
    required this.totalBytes,
    required this.oldBytes,
  });

  final int totalEntries;
  final int activeEntries;
  final int oldEntries;
  final int totalBytes;
  final int oldBytes;

  bool get isEmpty => totalEntries == 0;
  bool get hasOldEntries => oldEntries > 0;
}

class _TtsPlaybackAudioCacheEntry {
  const _TtsPlaybackAudioCacheEntry({
    required this.file,
    required this.modified,
    required this.bytes,
    required this.preserve,
  });

  final File file;
  final DateTime modified;
  final int bytes;
  final bool preserve;
}

Future<String?> resolveTtsOutputPath({
  required TtsOutputMode outputMode,
  void Function(String message)? onLog,
}) async {
  final timestamp = DateTime.now().millisecondsSinceEpoch;
  final suggestedName = '$ttsPlaybackAudioPrefix$timestamp.wav';
  if (outputMode == TtsOutputMode.play) {
    final tempDir = await getTemporaryDirectory();
    final path = p.join(tempDir.path, suggestedName);
    onLog?.call('TTS output will auto-play from: $path');
    return path;
  }

  try {
    final location = await getSaveLocation(
      suggestedName: suggestedName,
      acceptedTypeGroups: wavAudioFileTypeGroups,
    );
    if (location == null) {
      return null;
    }
    onLog?.call('TTS output save path selected: ${location.path}');
    return location.path;
  } catch (error) {
    final documents = await getApplicationDocumentsDirectory();
    final fallback = p.join(documents.path, suggestedName);
    onLog?.call(
      'Save picker unavailable; using fallback path: $fallback ($error)',
    );
    return fallback;
  }
}

Future<String?> resolveProducedTtsAudioPath({
  required String response,
  required String? requestedPath,
}) async {
  final audioPath = extractTtsAudioPath(response);
  if (audioPath != null && await File(audioPath).exists()) {
    return audioPath;
  }
  if (requestedPath != null && await File(requestedPath).exists()) {
    return requestedPath;
  }
  return null;
}

Future<TtsPlaybackAudioCleanupResult> pruneTtsPlaybackAudioCache({
  required Directory directory,
  int maxEntries = defaultTtsPlaybackAudioCacheEntryLimit,
  String? preservePath,
  void Function(String message)? onLog,
}) async {
  if (maxEntries < 1 || !await directory.exists()) {
    return const TtsPlaybackAudioCleanupResult(
      totalEntries: 0,
      keptEntries: 0,
      removedEntries: 0,
      removedBytes: 0,
    );
  }

  final entries = await _listTtsPlaybackAudioCacheEntries(
    directory: directory,
    preservePath: preservePath,
  );
  if (entries.length <= maxEntries) {
    return TtsPlaybackAudioCleanupResult(
      totalEntries: entries.length,
      keptEntries: entries.length,
      removedEntries: 0,
      removedBytes: 0,
    );
  }

  final sorted = _sortTtsPlaybackAudioCacheEntries(entries);
  final keep = sorted.take(maxEntries).map((entry) => entry.file.path).toSet();
  var removedEntries = 0;
  var removedBytes = 0;
  for (final entry in sorted.skip(maxEntries)) {
    if (keep.contains(entry.file.path)) {
      continue;
    }
    await entry.file.delete();
    removedEntries += 1;
    removedBytes += entry.bytes;
  }

  final result = TtsPlaybackAudioCleanupResult(
    totalEntries: entries.length,
    keptEntries: keep.length,
    removedEntries: removedEntries,
    removedBytes: removedBytes,
  );
  if (result.removedAny) {
    onLog?.call(ttsPlaybackAudioCleanupLogLine(result));
  }
  return result;
}

Future<TtsPlaybackAudioCacheSummary> inspectTtsPlaybackAudioCache({
  required Directory directory,
  int maxEntries = 1,
  String? preservePath,
}) async {
  if (maxEntries < 1 || !await directory.exists()) {
    return const TtsPlaybackAudioCacheSummary(
      totalEntries: 0,
      activeEntries: 0,
      oldEntries: 0,
      totalBytes: 0,
      oldBytes: 0,
    );
  }

  final entries = await _listTtsPlaybackAudioCacheEntries(
    directory: directory,
    preservePath: preservePath,
  );
  final sorted = _sortTtsPlaybackAudioCacheEntries(entries);
  final active = sorted.take(maxEntries).toList();
  final old = sorted.skip(maxEntries).toList();
  return TtsPlaybackAudioCacheSummary(
    totalEntries: entries.length,
    activeEntries: active.length,
    oldEntries: old.length,
    totalBytes: entries.fold(0, (total, entry) => total + entry.bytes),
    oldBytes: old.fold(0, (total, entry) => total + entry.bytes),
  );
}

String ttsPlaybackAudioCleanupLogLine(TtsPlaybackAudioCleanupResult result) {
  return 'TTS playback cache cleanup removed ${result.removedEntries} '
      '${result.removedEntries == 1 ? 'file' : 'files'} '
      '(${_formatTtsAudioFileSize(result.removedBytes)})';
}

String ttsPlaybackAudioCleanupSummary(TtsPlaybackAudioCleanupResult result) {
  if (!result.removedAny) {
    return 'TTS playback cache cleanup: no old files found';
  }
  return ttsPlaybackAudioCleanupLogLine(result);
}

String ttsPlaybackAudioCacheSummaryStatus(
  TtsPlaybackAudioCacheSummary summary,
) {
  if (summary.isEmpty) {
    return 'TTS playback cache: empty';
  }
  return 'TTS playback cache: ${summary.activeEntries} active, '
      '${summary.oldEntries} old (${_formatTtsAudioFileSize(summary.totalBytes)})';
}

bool canCleanTtsPlaybackAudioCache(TtsPlaybackAudioCacheSummary? summary) {
  return summary == null || summary.hasOldEntries;
}

String ttsPlaybackAudioCleanupTooltip(TtsPlaybackAudioCacheSummary? summary) {
  if (summary == null) {
    return 'Clean old TTS playback audio';
  }
  if (!summary.hasOldEntries) {
    return 'No old TTS playback audio';
  }
  final files = summary.oldEntries == 1 ? 'file' : 'files';
  return 'Clean ${summary.oldEntries} old TTS playback $files '
      '(${_formatTtsAudioFileSize(summary.oldBytes)})';
}

List<_TtsPlaybackAudioCacheEntry> _sortTtsPlaybackAudioCacheEntries(
  List<_TtsPlaybackAudioCacheEntry> entries,
) {
  return [...entries]..sort((left, right) {
    if (left.preserve != right.preserve) {
      return left.preserve ? -1 : 1;
    }
    return right.modified.compareTo(left.modified);
  });
}

Future<List<_TtsPlaybackAudioCacheEntry>> _listTtsPlaybackAudioCacheEntries({
  required Directory directory,
  String? preservePath,
}) async {
  final entries = <_TtsPlaybackAudioCacheEntry>[];
  await for (final entity in directory.list(followLinks: false)) {
    if (entity is! File || !_isTtsPlaybackAudioFile(entity)) {
      continue;
    }
    entries.add(await _ttsPlaybackAudioCacheEntry(entity, preservePath));
  }
  return entries;
}

bool _isTtsPlaybackAudioFile(File file) {
  final basename = p.basename(file.path);
  return basename.startsWith(ttsPlaybackAudioPrefix) &&
      basename.toLowerCase().endsWith('.wav');
}

Future<_TtsPlaybackAudioCacheEntry> _ttsPlaybackAudioCacheEntry(
  File file,
  String? preservePath,
) async {
  final stat = await file.stat();
  final preserve =
      preservePath != null &&
      p.equals(p.normalize(file.path), p.normalize(preservePath));
  return _TtsPlaybackAudioCacheEntry(
    file: file,
    modified: stat.modified,
    bytes: stat.size,
    preserve: preserve,
  );
}

String _formatTtsAudioFileSize(int bytes) {
  if (bytes < 1024) {
    return '$bytes B';
  }
  final kib = bytes / 1024;
  if (kib < 1024) {
    return '${_formatCompactNumber(kib)} KiB';
  }
  final mib = kib / 1024;
  return '${_formatCompactNumber(mib)} MiB';
}

String _formatCompactNumber(double value) {
  final fixed = value.toStringAsFixed(value >= 10 ? 0 : 1);
  return fixed.endsWith('.0') ? fixed.substring(0, fixed.length - 2) : fixed;
}

TtsAudioAction ttsAudioActionForResult({
  required TtsOutputMode outputMode,
  required String? audioPath,
}) {
  if (audioPath == null) {
    return const TtsAudioAction(
      kind: TtsAudioActionKind.missing,
      logLine: 'TTS runtime did not produce a playable audio file yet',
      errorMessage: missingTtsAudioMessage,
    );
  }
  if (outputMode == TtsOutputMode.save) {
    return TtsAudioAction(
      kind: TtsAudioActionKind.saved,
      audioPath: audioPath,
      logLine: 'TTS audio saved: $audioPath',
    );
  }
  return TtsAudioAction(
    kind: TtsAudioActionKind.play,
    audioPath: audioPath,
    logLine: 'Playing TTS audio: $audioPath',
  );
}

String? extractTtsAudioPath(String response) {
  final savedMatch = RegExp(
    r'Audio saved to:\s*(.+?)(?:\r?\n|$)',
    caseSensitive: false,
  ).firstMatch(response);
  if (savedMatch != null) {
    return savedMatch.group(1)?.trim();
  }

  for (final line in response.split(RegExp(r'\r?\n'))) {
    final trimmed = line.trim();
    if (RegExp(
      r'\.(wav|mp3|m4a|aac)$',
      caseSensitive: false,
    ).hasMatch(trimmed)) {
      return trimmed.replaceFirst('file://', '');
    }
  }
  return null;
}
