import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../models/model_file_helpers.dart';

const String defaultKaggleModelHandle = 'google/gemma/tfLite/gemma-2b-it';

class KaggleDownloadResult {
  const KaggleDownloadResult({
    required this.file,
    required this.bytes,
    required this.skipped,
  });

  final File file;
  final int bytes;
  final bool skipped;
}

class KaggleArchiveExtractionResult {
  const KaggleArchiveExtractionResult({
    required this.files,
    required this.skippedEntries,
    required this.unsafeEntries,
  });

  final List<File> files;
  final int skippedEntries;
  final int unsafeEntries;
}

String effectiveKaggleModelHandle({
  required String input,
  required String fallback,
}) {
  final handle = normalizeKaggleModelHandle(input);
  if (handle.isNotEmpty) {
    return handle;
  }
  return normalizeKaggleModelHandle(fallback);
}

String kaggleModelChangeLogLine({
  required String input,
  required String fallback,
}) {
  final handle = normalizeKaggleModelHandle(input);
  if (handle.isNotEmpty) {
    return 'Kaggle model set to: $handle';
  }
  return 'Kaggle model cleared; using default: '
      '${normalizeKaggleModelHandle(fallback)}';
}

String normalizeKaggleModelHandle(String value) {
  final raw = value.trim();
  if (raw.isEmpty) {
    return '';
  }
  final withoutScheme = raw.startsWith('kaggle://')
      ? raw.substring('kaggle://'.length)
      : raw;
  final lowerInput = withoutScheme.toLowerCase();
  final parseableInput =
      lowerInput.startsWith('kaggle.com/') ||
          lowerInput.startsWith('www.kaggle.com/')
      ? 'https://$withoutScheme'
      : withoutScheme;
  final parsed = Uri.tryParse(parseableInput);
  final fromUri = _kaggleModelHandleFromUri(parsed);
  if (fromUri != null) {
    return fromUri;
  }
  return _normalizeKaggleHandleSegments(withoutScheme.split('/'));
}

String kaggleModelCacheDirectoryName(String handle) {
  final normalized = normalizeKaggleModelHandle(handle);
  return normalized.isEmpty ? 'model' : normalized.replaceAll('/', '__');
}

String kaggleModelArchiveFilename(String handle) {
  final normalized = normalizeKaggleModelHandle(handle);
  final parts = normalized.split('/').where((part) => part.isNotEmpty).toList();
  final variation = parts.length >= 4 ? parts[3] : 'model';
  final version = parts.length >= 5 ? parts[4] : '1';
  return '${variation}_v$version.tar.gz';
}

String kaggleDownloadTargetFilename({
  required String handle,
  required String filePath,
}) {
  final normalizedFile = filePath.trim();
  if (normalizedFile.isEmpty) {
    return kaggleModelArchiveFilename(handle);
  }
  if (!isSafeRelativePath(normalizedFile)) {
    throw StateError('Kaggle file path must be a safe relative path');
  }
  return p.basename(normalizedFile);
}

String kaggleDownloadResultLogLine({
  required String filename,
  required KaggleDownloadResult result,
}) {
  final bytes = formatByteCount(result.bytes);
  return result.skipped
      ? 'Skipped existing Kaggle file: $filename ($bytes)'
      : 'Downloaded Kaggle $filename ($bytes)';
}

List<String> kaggleArchiveExtractionLogLines(
  KaggleArchiveExtractionResult result,
) {
  return [
    'Extracted Kaggle archive: ${_counted(result.files.length, 'file')}',
    if (result.skippedEntries > 0)
      'Skipped ${_counted(result.skippedEntries, 'non-file archive entry')}',
    if (result.unsafeEntries > 0)
      'Skipped ${_counted(result.unsafeEntries, 'unsafe archive entry')}',
  ];
}

bool isKaggleArchiveFilename(String filename) {
  final lower = filename.toLowerCase();
  return lower.endsWith('.tar.gz') || lower.endsWith('.tgz');
}

String kaggleDownloadStatusForError(Object error) {
  final message = error.toString().toLowerCase();
  if (message.contains('401') || message.contains('403')) {
    return 'Needs Kaggle credentials';
  }
  if (message.contains('supported mobile model') ||
      message.contains('kaggle file path')) {
    return 'No mobile model file';
  }
  return 'Failed';
}

Future<KaggleArchiveExtractionResult> extractKaggleModelArchive({
  required File archive,
  required Directory targetDir,
  void Function(String message)? onLog,
}) async {
  if (!isKaggleArchiveFilename(archive.path)) {
    return const KaggleArchiveExtractionResult(
      files: [],
      skippedEntries: 1,
      unsafeEntries: 0,
    );
  }
  final archiveBytes = await archive.readAsBytes();
  final tarBytes = gzip.decode(archiveBytes);
  await targetDir.create(recursive: true);
  return _extractTarBytes(tarBytes, targetDir: targetDir, onLog: onLog);
}

String friendlyKaggleDownloadError(Object error, {required String handle}) {
  final raw = error.toString();
  final lower = raw.toLowerCase();
  if (lower.contains('401') || lower.contains('403')) {
    return '$raw. Paste Kaggle credentials as username:key for $handle.';
  }
  if (lower.contains('supported mobile model')) {
    return '$raw. Enter a Kaggle file path that points to one of: '
        '${preferredMobileModelExtensions.join(', ')}.';
  }
  return raw;
}

String kaggleApiModelDownloadPath({
  required String handle,
  String filePath = '',
}) {
  final normalized = normalizeKaggleModelHandle(handle);
  final parts = normalized.split('/').where((part) => part.isNotEmpty).toList();
  if (parts.length < 4 || parts.length > 5) {
    throw StateError(
      'Kaggle model handle must be owner/model/framework/variation',
    );
  }
  final versioned = [...parts.take(4), parts.length == 5 ? parts[4] : '1'];
  final encodedHandle = versioned.map(Uri.encodeComponent).join('/');
  final normalizedFile = filePath.trim();
  if (normalizedFile.isEmpty) {
    return '/api/v1/models/$encodedHandle/download';
  }
  if (!isSafeRelativePath(normalizedFile)) {
    throw StateError('Kaggle file path must be a safe relative path');
  }
  final encodedFile = normalizedFile
      .split('/')
      .map(Uri.encodeComponent)
      .join('/');
  return '/api/v1/models/$encodedHandle/download/$encodedFile';
}

class KaggleModelClient {
  KaggleModelClient({
    http.Client? httpClient,
    this.baseUrl = 'https://www.kaggle.com',
    this.userAgent = 'aqli-edge-example/0.1.0',
  }) : _http = httpClient ?? http.Client();

  final http.Client _http;
  final String baseUrl;
  final String userAgent;

  void close() {
    _http.close();
  }

  Future<KaggleDownloadResult> downloadModel({
    required String handle,
    required File target,
    String filePath = '',
    String credentials = '',
    void Function(double completedFiles, int fileCount, String filename)?
    onProgress,
    void Function(String message)? onLog,
  }) async {
    final path = kaggleApiModelDownloadPath(handle: handle, filePath: filePath);
    final uri = Uri.parse('$baseUrl$path');
    final request = http.Request('GET', uri)
      ..headers.addAll(_headers(credentials: credentials));
    final response = await _http.send(request);
    if (response.statusCode != 200) {
      final body = await response.stream.transform(utf8.decoder).join();
      throw HttpException(
        'Kaggle download failed with ${response.statusCode}: '
        '${compactBody(body)}',
        uri: uri,
      );
    }

    final totalBytes = response.contentLength;
    if (totalBytes != null && await target.exists()) {
      final existingBytes = await target.length();
      if (existingBytes == totalBytes) {
        final stalePart = File('${target.path}.part');
        if (await stalePart.exists()) {
          await stalePart.delete();
        }
        onProgress?.call(1, 1, p.basename(target.path));
        return KaggleDownloadResult(
          file: target,
          bytes: existingBytes,
          skipped: true,
        );
      }
      onLog?.call(
        'Replacing size-mismatched Kaggle file: ${p.basename(target.path)} '
        '(${formatByteCount(existingBytes)} != ${formatByteCount(totalBytes)})',
      );
    }

    await target.parent.create(recursive: true);
    final part = File('${target.path}.part');
    if (await part.exists()) {
      await part.delete();
    }

    var downloadedBytes = 0;
    final sink = part.openWrite();
    var sinkClosed = false;
    try {
      await for (final chunk in response.stream) {
        downloadedBytes += chunk.length;
        sink.add(chunk);
        final progress = totalBytes == null || totalBytes == 0
            ? 0.0
            : downloadedBytes / totalBytes;
        onProgress?.call(progress, 1, p.basename(target.path));
      }
      await sink.flush();
      await sink.close();
      sinkClosed = true;

      if (totalBytes != null && downloadedBytes != totalBytes) {
        throw StateError(
          '${p.basename(target.path)} downloaded $downloadedBytes of '
          '$totalBytes bytes',
        );
      }
      if (await target.exists()) {
        await target.delete();
      }
      await part.rename(target.path);
    } catch (_) {
      if (!sinkClosed) {
        try {
          await sink.close();
        } catch (_) {
          // Best-effort close before deleting the partial file.
        }
      }
      if (await part.exists()) {
        await part.delete();
      }
      rethrow;
    }

    onProgress?.call(1, 1, p.basename(target.path));
    return KaggleDownloadResult(
      file: target,
      bytes: downloadedBytes,
      skipped: false,
    );
  }

  Map<String, String> _headers({required String credentials}) {
    final normalized = credentials.trim();
    return {
      'User-Agent': userAgent,
      if (normalized.isNotEmpty)
        'Authorization': 'Basic ${base64Encode(utf8.encode(normalized))}',
    };
  }
}

String? _kaggleModelHandleFromUri(Uri? uri) {
  if (uri == null) {
    return null;
  }
  if (!uri.hasScheme) {
    return null;
  }
  final host = uri.host.toLowerCase();
  if (uri.hasScheme && host != 'kaggle.com' && host != 'www.kaggle.com') {
    return null;
  }

  final segments = uri.pathSegments
      .map((segment) => segment.trim())
      .where((segment) => segment.isNotEmpty)
      .toList();
  if (segments.isEmpty) {
    return null;
  }
  if (segments.first == 'api' &&
      segments.length >= 9 &&
      segments[1] == 'v1' &&
      segments[2] == 'models') {
    return _normalizeKaggleHandleSegments(segments.sublist(3, 8));
  }
  if (segments.first == 'models' && segments.length >= 5) {
    return _normalizeKaggleHandleSegments(segments.sublist(1, 5));
  }
  return null;
}

KaggleArchiveExtractionResult _extractTarBytes(
  List<int> bytes, {
  required Directory targetDir,
  void Function(String message)? onLog,
}) {
  final files = <File>[];
  var offset = 0;
  var skippedEntries = 0;
  var unsafeEntries = 0;
  String? pendingLongName;

  while (offset + 512 <= bytes.length) {
    final header = bytes.sublist(offset, offset + 512);
    offset += 512;
    if (header.every((byte) => byte == 0)) {
      break;
    }

    final typeFlag = header[156];
    final rawName = pendingLongName ?? _tarString(header, 0, 100);
    pendingLongName = null;
    final prefix = _tarString(header, 345, 155);
    final name = prefix.isEmpty ? rawName : '$prefix/$rawName';
    final size = _tarOctal(header, 124, 12);
    final dataStart = offset;
    final dataEnd = dataStart + size;
    if (dataEnd > bytes.length) {
      throw StateError('Kaggle archive ended before entry data was complete');
    }
    final data = bytes.sublist(dataStart, dataEnd);
    offset = dataStart + _tarPaddedSize(size);

    if (typeFlag == 76) {
      pendingLongName = _bytesToString(data).split('\u0000').first.trim();
      continue;
    }
    if (typeFlag == 53) {
      final safeDirPath = _safeArchivePath(name);
      if (safeDirPath == null) {
        unsafeEntries++;
        onLog?.call('Skipped unsafe Kaggle archive entry: $name');
        continue;
      }
      Directory(
        p.join(targetDir.path, safeDirPath),
      ).createSync(recursive: true);
      skippedEntries++;
      continue;
    }
    if (typeFlag != 0 && typeFlag != 48) {
      skippedEntries++;
      continue;
    }
    final safePath = _safeArchivePath(name);
    if (safePath == null) {
      unsafeEntries++;
      onLog?.call('Skipped unsafe Kaggle archive entry: $name');
      continue;
    }
    final target = File(p.join(targetDir.path, safePath));
    final normalizedTargetDir = p.normalize(targetDir.path);
    final normalizedTarget = p.normalize(target.path);
    if (!p.isWithin(normalizedTargetDir, normalizedTarget)) {
      unsafeEntries++;
      onLog?.call('Skipped unsafe Kaggle archive entry: $name');
      continue;
    }
    target.parent.createSync(recursive: true);
    target.writeAsBytesSync(data, flush: true);
    files.add(target);
  }

  return KaggleArchiveExtractionResult(
    files: List.unmodifiable(files),
    skippedEntries: skippedEntries,
    unsafeEntries: unsafeEntries,
  );
}

String _normalizeKaggleHandleSegments(Iterable<String> rawSegments) {
  final segments = rawSegments
      .map((segment) => segment.trim())
      .where((segment) => segment.isNotEmpty)
      .toList();
  if (segments.length >= 6 &&
      segments[0] == 'api' &&
      segments[1] == 'v1' &&
      segments[2] == 'models') {
    return _normalizeKaggleHandleSegments(segments.sublist(3));
  }
  if (segments.isNotEmpty && segments.first == 'models') {
    return _normalizeKaggleHandleSegments(segments.skip(1));
  }
  if (segments.length >= 6 && segments[4] == 'versions') {
    return segments.take(4).followedBy([segments[5]]).join('/');
  }
  if (segments.length >= 6 && segments[5] == 'download') {
    return segments.take(5).join('/');
  }
  if (segments.length >= 5 && segments[4] == 'download') {
    return segments.take(4).join('/');
  }
  if (segments.length >= 5 && int.tryParse(segments[4]) != null) {
    return segments.take(5).join('/');
  }
  return segments.take(4).join('/');
}

String? _safeArchivePath(String value) {
  final normalized = p.normalize(value.replaceAll('\\', '/'));
  if (normalized.isEmpty ||
      normalized == '.' ||
      p.isAbsolute(normalized) ||
      p.split(normalized).contains('..')) {
    return null;
  }
  return normalized;
}

int _tarPaddedSize(int size) {
  return ((size + 511) ~/ 512) * 512;
}

int _tarOctal(List<int> bytes, int start, int length) {
  final raw = _tarString(bytes, start, length).trim();
  if (raw.isEmpty) {
    return 0;
  }
  return int.parse(raw, radix: 8);
}

String _tarString(List<int> bytes, int start, int length) {
  final end = (start + length).clamp(0, bytes.length);
  final data = bytes.sublist(start, end);
  return _bytesToString(data).split('\u0000').first.trim();
}

String _bytesToString(List<int> bytes) {
  return latin1.decode(bytes, allowInvalid: true);
}

String _counted(int count, String singular) {
  return '$count ${count == 1 ? singular : '${singular}s'}';
}
