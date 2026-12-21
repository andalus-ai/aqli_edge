import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/model_file_helpers.dart';
import 'hugging_face_repositories.dart';

class HuggingFaceDownloadProgress {
  const HuggingFaceDownloadProgress({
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

class HuggingFaceDownloadResult {
  const HuggingFaceDownloadResult({
    required this.file,
    required this.bytes,
    required this.skipped,
  });

  final File file;
  final int bytes;
  final bool skipped;
}

String huggingFaceDownloadResultLogLine({
  required String filename,
  required HuggingFaceDownloadResult result,
}) {
  final bytes = formatByteCount(result.bytes);
  return result.skipped
      ? 'Skipped existing file: $filename ($bytes)'
      : 'Downloaded $filename ($bytes)';
}

class HuggingFaceModelClient {
  HuggingFaceModelClient({
    http.Client? httpClient,
    this.baseUrl = 'https://huggingface.co',
    this.revision = 'main',
    this.userAgent = 'aqli-edge-example/0.1.0',
  }) : _http = httpClient ?? http.Client();

  final http.Client _http;
  final String baseUrl;
  final String revision;
  final String userAgent;

  void close() {
    _http.close();
  }

  Future<List<String>> fetchFiles({
    required String repository,
    String token = '',
  }) async {
    final normalizedRepository = normalizeHuggingFaceRepository(repository);
    if (normalizedRepository.isEmpty) {
      throw StateError('Hugging Face repository is required');
    }
    final uri = Uri.parse(
      '$baseUrl/api/models/${repositoryPathForUrl(normalizedRepository)}?siblings=true',
    );
    final response = await _http.get(
      uri,
      headers: _headers(token: token, json: true),
    );
    if (response.statusCode != 200) {
      throw HttpException(
        'metadata request failed with ${response.statusCode}: '
        '${compactBody(response.body)}',
        uri: uri,
      );
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, Object?>) {
      throw const FormatException('Hugging Face metadata was not an object');
    }
    final siblings = decoded['siblings'];
    if (siblings is! List) {
      return const [];
    }

    final files = <String>[];
    for (final item in siblings) {
      if (item is! Map) {
        continue;
      }
      final rawName = item['rfilename'] ?? item['filename'];
      final filename = rawName?.toString().trim();
      if (filename == null || filename.isEmpty || filename.startsWith('.')) {
        continue;
      }
      files.add(filename);
    }
    files.sort(compareRepositoryFiles);
    return files;
  }

  Future<HuggingFaceDownloadResult> downloadFile({
    required String repository,
    required String filename,
    required File target,
    required int fileIndex,
    required int fileCount,
    String token = '',
    void Function(HuggingFaceDownloadProgress progress)? onProgress,
    void Function(String message)? onLog,
  }) async {
    final normalizedRepository = normalizeHuggingFaceRepository(repository);
    if (normalizedRepository.isEmpty) {
      throw StateError('Hugging Face repository is required');
    }
    final encodedFilename = filename
        .split('/')
        .map(Uri.encodeComponent)
        .join('/');
    final uri = Uri.parse(
      '$baseUrl/${repositoryPathForUrl(normalizedRepository)}/resolve/$revision/$encodedFilename',
    );
    final request = http.Request('GET', uri)
      ..headers.addAll(_headers(token: token));
    final response = await _http.send(request);
    if (response.statusCode != 200) {
      final body = await response.stream.transform(utf8.decoder).join();
      throw HttpException(
        '$filename failed with ${response.statusCode}: ${compactBody(body)}',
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
        onProgress?.call(
          HuggingFaceDownloadProgress(
            completedFiles: fileIndex + 1,
            fileCount: fileCount,
            filename: filename,
            skipped: true,
          ),
        );
        return HuggingFaceDownloadResult(
          file: target,
          bytes: existingBytes,
          skipped: true,
        );
      }
      onLog?.call(
        'Replacing size-mismatched file: $filename '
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
        final fileProgress = totalBytes == null || totalBytes == 0
            ? 0.0
            : downloadedBytes / totalBytes;
        onProgress?.call(
          HuggingFaceDownloadProgress(
            completedFiles: fileIndex + fileProgress,
            fileCount: fileCount,
            filename: filename,
          ),
        );
      }
      await sink.flush();
      await sink.close();
      sinkClosed = true;

      if (totalBytes != null && downloadedBytes != totalBytes) {
        throw StateError(
          '$filename downloaded $downloadedBytes of $totalBytes bytes',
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

    onProgress?.call(
      HuggingFaceDownloadProgress(
        completedFiles: fileIndex + 1,
        fileCount: fileCount,
        filename: filename,
      ),
    );
    return HuggingFaceDownloadResult(
      file: target,
      bytes: downloadedBytes,
      skipped: false,
    );
  }

  Map<String, String> _headers({required String token, bool json = false}) {
    return {
      'User-Agent': userAgent,
      if (json) 'Accept': 'application/json',
      if (token.trim().isNotEmpty) 'Authorization': 'Bearer ${token.trim()}',
    };
  }
}
