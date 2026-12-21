import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/services/kaggle_models.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

void main() {
  group('KaggleModelClient', () {
    test('downloads a specific model file with basic auth', () async {
      late http.BaseRequest capturedRequest;
      final client = KaggleModelClient(
        baseUrl: 'https://example.test',
        userAgent: 'aqli-edge-test/1.0',
        httpClient: _RecordingClient((request) {
          capturedRequest = request;
          return http.StreamedResponse(
            Stream.value([1, 2, 3, 4]),
            200,
            contentLength: 4,
          );
        }),
      );
      final dir = await Directory.systemTemp.createTemp('aqli_edge_kaggle_');
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });
      final progress = <String>[];

      final result = await client.downloadModel(
        handle: 'https://www.kaggle.com/models/google/gemma/tfLite/mobile',
        filePath: 'model.tflite',
        target: File(p.join(dir.path, 'model.tflite')),
        credentials: 'user:key',
        onProgress: (completedFiles, fileCount, filename) {
          progress.add('$completedFiles/$fileCount:$filename');
        },
      );

      expect(result.skipped, isFalse);
      expect(result.bytes, 4);
      expect(await result.file.readAsBytes(), [1, 2, 3, 4]);
      expect(
        capturedRequest.url.toString(),
        'https://example.test/api/v1/models/google/gemma/tfLite/mobile/1/download/model.tflite',
      );
      expect(capturedRequest.headers['User-Agent'], 'aqli-edge-test/1.0');
      expect(
        capturedRequest.headers['Authorization'],
        'Basic ${base64Encode(utf8.encode('user:key'))}',
      );
      expect(progress.last, '1.0/1:model.tflite');
    });

    test('reuses same-size cached Kaggle targets', () async {
      final client = KaggleModelClient(
        baseUrl: 'https://example.test',
        httpClient: _RecordingClient((request) {
          return http.StreamedResponse(
            Stream.value([9, 9, 9]),
            200,
            contentLength: 3,
          );
        }),
      );
      final dir = await Directory.systemTemp.createTemp(
        'aqli_edge_kaggle_cached_',
      );
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });
      final target = File(p.join(dir.path, 'model.tflite'));
      final stalePart = File('${target.path}.part');
      await target.writeAsBytes([1, 2, 3]);
      await stalePart.writeAsBytes([9]);

      final result = await client.downloadModel(
        handle: 'google/gemma/tfLite/mobile/2',
        filePath: 'model.tflite',
        target: target,
      );

      expect(result.skipped, isTrue);
      expect(await target.readAsBytes(), [1, 2, 3]);
      expect(await stalePart.exists(), isFalse);
    });

    test('reports non-200 Kaggle responses', () async {
      final client = KaggleModelClient(
        baseUrl: 'https://example.test',
        httpClient: _RecordingClient((request) {
          return _textResponse(403, 'Access denied');
        }),
      );

      expect(
        () => client.downloadModel(
          handle: 'google/gemma/tfLite/mobile',
          target: File('/tmp/model.tar.gz'),
        ),
        throwsA(
          isA<HttpException>().having(
            (error) => error.message,
            'message',
            contains('Kaggle download failed with 403'),
          ),
        ),
      );
    });
  });
}

class _RecordingClient extends http.BaseClient {
  _RecordingClient(this._handler);

  final FutureOr<http.StreamedResponse> Function(http.BaseRequest request)
  _handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    return _handler(request);
  }
}

http.StreamedResponse _textResponse(int statusCode, String body) {
  return http.StreamedResponse(
    Stream.value(utf8.encode(body)),
    statusCode,
    contentLength: utf8.encode(body).length,
  );
}
