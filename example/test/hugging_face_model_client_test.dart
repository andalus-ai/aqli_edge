import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/services/hugging_face_model_client.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

void main() {
  group('HuggingFaceModelClient', () {
    test(
      'fetchFiles parses metadata, sorts files, and sends auth headers',
      () async {
        late http.BaseRequest capturedRequest;
        final client = HuggingFaceModelClient(
          baseUrl: 'https://example.test',
          userAgent: 'aqli-edge-test/1.0',
          httpClient: _RecordingClient((request) {
            capturedRequest = request;
            return _jsonResponse({
              'siblings': [
                {'rfilename': 'README.md'},
                {'rfilename': '.hidden'},
                {'rfilename': 'tokenizer.json'},
                {'filename': 'model.onnx'},
                {'rfilename': 'mobile actions.litertlm'},
                'ignored',
              ],
            });
          }),
        );

        final files = await client.fetchFiles(
          repository: 'org/mobile model',
          token: ' hf_token ',
        );

        expect(files, [
          'mobile actions.litertlm',
          'model.onnx',
          'tokenizer.json',
          'README.md',
        ]);
        expect(
          capturedRequest.url.toString(),
          'https://example.test/api/models/org/mobile%20model?siblings=true',
        );
        expect(capturedRequest.headers['Accept'], 'application/json');
        expect(capturedRequest.headers['Authorization'], 'Bearer hf_token');
        expect(capturedRequest.headers['User-Agent'], 'aqli-edge-test/1.0');
      },
    );

    test('normalizes copied Hugging Face URLs before requests', () async {
      final requestedUrls = <String>[];
      final client = HuggingFaceModelClient(
        baseUrl: 'https://example.test',
        httpClient: _RecordingClient((request) {
          requestedUrls.add(request.url.toString());
          if (request.url.path.startsWith('/api/models/')) {
            return _jsonResponse({
              'siblings': [
                {'rfilename': 'model.litertlm'},
              ],
            });
          }
          return http.StreamedResponse(
            Stream.value([1, 2, 3]),
            200,
            contentLength: 3,
          );
        }),
      );
      final dir = await Directory.systemTemp.createTemp('aqli_edge_hf_url_');
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });

      await client.fetchFiles(
        repository: 'https://huggingface.co/org/model/tree/main',
      );
      await client.downloadFile(
        repository: 'git@hf.co:org/model.git',
        filename: 'model.litertlm',
        target: File(p.join(dir.path, 'model.litertlm')),
        fileIndex: 0,
        fileCount: 1,
      );

      expect(requestedUrls, [
        'https://example.test/api/models/org/model?siblings=true',
        'https://example.test/org/model/resolve/main/model.litertlm',
      ]);
    });

    test('fetchFiles reports non-200 metadata responses', () async {
      final client = HuggingFaceModelClient(
        baseUrl: 'https://example.test',
        httpClient: _RecordingClient((request) {
          return _textResponse(
            401,
            'Access to model is restricted. Please log in.',
          );
        }),
      );

      expect(
        () => client.fetchFiles(repository: 'org/restricted'),
        throwsA(
          isA<HttpException>().having(
            (error) => error.message,
            'message',
            contains('metadata request failed with 401'),
          ),
        ),
      );
    });

    test(
      'downloadFile streams bytes, reports progress, and writes atomically',
      () async {
        late http.BaseRequest capturedRequest;
        final client = HuggingFaceModelClient(
          baseUrl: 'https://example.test',
          revision: 'refs/pr/1',
          httpClient: _RecordingClient((request) {
            capturedRequest = request;
            return http.StreamedResponse(
              Stream.fromIterable([utf8.encode('abc'), utf8.encode('def')]),
              200,
              contentLength: 6,
            );
          }),
        );
        final dir = await Directory.systemTemp.createTemp(
          'aqli_edge_hf_download_',
        );
        addTearDown(() async {
          if (await dir.exists()) {
            await dir.delete(recursive: true);
          }
        });

        final progress = <HuggingFaceDownloadProgress>[];
        final result = await client.downloadFile(
          repository: 'org/mobile model',
          filename: 'nested/mobile actions.litertlm',
          target: File(p.join(dir.path, 'nested', 'mobile actions.litertlm')),
          fileIndex: 1,
          fileCount: 3,
          token: 'secret',
          onProgress: progress.add,
        );

        expect(result.skipped, isFalse);
        expect(result.bytes, 6);
        expect(await result.file.readAsString(), 'abcdef');
        expect(await File('${result.file.path}.part').exists(), isFalse);
        expect(
          capturedRequest.url.toString(),
          'https://example.test/org/mobile%20model/resolve/refs/pr/1/nested/mobile%20actions.litertlm',
        );
        expect(capturedRequest.headers['Authorization'], 'Bearer secret');
        expect(progress.map((event) => event.completedFiles), [1.5, 2.0, 2.0]);
        expect(
          progress.every(
            (event) => event.filename == 'nested/mobile actions.litertlm',
          ),
          isTrue,
        );
      },
    );

    test('downloadFile reuses same-size cached target', () async {
      final client = HuggingFaceModelClient(
        baseUrl: 'https://example.test',
        httpClient: _RecordingClient((request) {
          return http.StreamedResponse(
            Stream.value(utf8.encode('unused')),
            200,
            contentLength: 6,
          );
        }),
      );
      final dir = await Directory.systemTemp.createTemp('aqli_edge_hf_cached_');
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });
      final target = File(p.join(dir.path, 'model.litertlm'));
      final stalePart = File('${target.path}.part');
      await target.writeAsString('cached');
      await stalePart.writeAsString('stale partial');

      final progress = <HuggingFaceDownloadProgress>[];
      final result = await client.downloadFile(
        repository: 'org/model',
        filename: 'model.litertlm',
        target: target,
        fileIndex: 0,
        fileCount: 1,
        onProgress: progress.add,
      );

      expect(result.skipped, isTrue);
      expect(result.bytes, 6);
      expect(await target.readAsString(), 'cached');
      expect(await stalePart.exists(), isFalse);
      expect(progress.single.skipped, isTrue);
      expect(progress.single.completedFiles, 1);
    });

    test('formats download result log lines with byte units', () {
      expect(
        huggingFaceDownloadResultLogLine(
          filename: 'model.litertlm',
          result: HuggingFaceDownloadResult(
            file: File('/tmp/model.litertlm'),
            bytes: 1536,
            skipped: false,
          ),
        ),
        'Downloaded model.litertlm (1.5 KB)',
      );
      expect(
        huggingFaceDownloadResultLogLine(
          filename: 'model.litertlm',
          result: HuggingFaceDownloadResult(
            file: File('/tmp/model.litertlm'),
            bytes: 2048,
            skipped: true,
          ),
        ),
        'Skipped existing file: model.litertlm (2.0 KB)',
      );
    });

    test('downloadFile logs size mismatches with byte units', () async {
      final client = HuggingFaceModelClient(
        baseUrl: 'https://example.test',
        httpClient: _RecordingClient((request) {
          return http.StreamedResponse(
            Stream.value(utf8.encode('replacement')),
            200,
            contentLength: 11,
          );
        }),
      );
      final dir = await Directory.systemTemp.createTemp(
        'aqli_edge_hf_mismatch_',
      );
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });
      final target = File(p.join(dir.path, 'model.litertlm'));
      await target.writeAsString('old');

      final logs = <String>[];
      final result = await client.downloadFile(
        repository: 'org/model',
        filename: 'model.litertlm',
        target: target,
        fileIndex: 0,
        fileCount: 1,
        onLog: logs.add,
      );

      expect(result.skipped, isFalse);
      expect(logs, [
        'Replacing size-mismatched file: model.litertlm (3 B != 11 B)',
      ]);
      expect(await target.readAsString(), 'replacement');
    });

    test('downloadFile removes partial files when the stream fails', () async {
      final client = HuggingFaceModelClient(
        baseUrl: 'https://example.test',
        httpClient: _RecordingClient((request) {
          return http.StreamedResponse(
            Stream<List<int>>.multi((controller) {
              controller.add(utf8.encode('partial'));
              controller.addError(StateError('network interrupted'));
              controller.close();
            }),
            200,
            contentLength: 20,
          );
        }),
      );
      final dir = await Directory.systemTemp.createTemp(
        'aqli_edge_hf_partial_',
      );
      addTearDown(() async {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });
      final target = File(p.join(dir.path, 'model.litertlm'));

      await expectLater(
        client.downloadFile(
          repository: 'org/model',
          filename: 'model.litertlm',
          target: target,
          fileIndex: 0,
          fileCount: 1,
        ),
        throwsA(isA<StateError>()),
      );

      expect(await target.exists(), isFalse);
      expect(await File('${target.path}.part').exists(), isFalse);
    });

    test(
      'downloadFile rejects short downloads before replacing target',
      () async {
        final client = HuggingFaceModelClient(
          baseUrl: 'https://example.test',
          httpClient: _RecordingClient((request) {
            return http.StreamedResponse(
              Stream.value(utf8.encode('short')),
              200,
              contentLength: 10,
            );
          }),
        );
        final dir = await Directory.systemTemp.createTemp(
          'aqli_edge_hf_short_',
        );
        addTearDown(() async {
          if (await dir.exists()) {
            await dir.delete(recursive: true);
          }
        });
        final target = File(p.join(dir.path, 'model.litertlm'));
        await target.writeAsString('previous');

        await expectLater(
          client.downloadFile(
            repository: 'org/model',
            filename: 'model.litertlm',
            target: target,
            fileIndex: 0,
            fileCount: 1,
          ),
          throwsA(
            isA<StateError>().having(
              (error) => error.message,
              'message',
              contains('downloaded 5 of 10 bytes'),
            ),
          ),
        );

        expect(await target.readAsString(), 'previous');
        expect(await File('${target.path}.part').exists(), isFalse);
      },
    );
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

http.StreamedResponse _jsonResponse(Map<String, Object?> body) {
  return _textResponse(200, jsonEncode(body));
}

http.StreamedResponse _textResponse(int statusCode, String body) {
  return http.StreamedResponse(
    Stream.value(utf8.encode(body)),
    statusCode,
    contentLength: utf8.encode(body).length,
  );
}
