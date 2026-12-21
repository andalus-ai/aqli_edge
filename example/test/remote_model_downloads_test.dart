import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge/aqli_edge.dart';
import 'package:aqli_edge_example/src/services/hugging_face_model_client.dart';
import 'package:aqli_edge_example/src/services/kaggle_models.dart';
import 'package:aqli_edge_example/src/services/remote_model_downloads.dart';
import 'package:aqli_edge_example/src/services/remote_model_manifest.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

void main() {
  group('remote model downloads', () {
    test('downloads Hugging Face mobile artifacts and writes manifest', () async {
      final requests = <String>[];
      final client = HuggingFaceModelClient(
        baseUrl: 'https://example.test',
        httpClient: _RecordingClient((request) {
          requests.add(request.url.toString());
          if (request.url.path.startsWith('/api/models/')) {
            return _jsonResponse({
              'siblings': [
                {'rfilename': 'README.md'},
                {'rfilename': 'tokenizer.json'},
                {'rfilename': 'model.litertlm'},
              ],
            });
          }
          final bytes = utf8.encode(p.basename(request.url.path));
          return http.StreamedResponse(
            Stream.value(bytes),
            200,
            contentLength: bytes.length,
          );
        }),
      );
      final dir = await Directory.systemTemp.createTemp(
        'aqli_edge_hf_remote_download_',
      );
      addTearDown(() async {
        client.close();
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });

      final logs = <String>[];
      final progress = <RemoteModelDownloadProgress>[];
      final result = await downloadHuggingFaceMobileModel(
        client: client,
        repository: 'org/mobile-model',
        token: 'hf-token',
        targetDir: dir,
        format: AqliEdgeModelFormat.litert,
        onProgress: progress.add,
        onLog: logs.add,
      );
      final manifest = await readRemoteModelManifest(dir);

      expect(result.primaryModel.path, p.join(dir.path, 'model.litertlm'));
      expect(result.manifest, isNotNull);
      expect(manifest?.manifest.selectedArtifact, 'model.litertlm');
      expect(await File(p.join(dir.path, 'tokenizer.json')).exists(), isTrue);
      expect(
        requests,
        containsAll([
          'https://example.test/api/models/org/mobile-model?siblings=true',
          'https://example.test/org/mobile-model/resolve/main/model.litertlm',
          'https://example.test/org/mobile-model/resolve/main/tokenizer.json',
        ]),
      );
      expect(
        logs,
        contains(
          'Found 3 repository files; downloading 1 model artifact and 1 sidecar',
        ),
      );
      expect(
        logs.any((log) => log.startsWith('Model manifest written:')),
        isTrue,
      );
      expect(progress.map((event) => event.filename).toSet(), {
        'model.litertlm',
        'tokenizer.json',
      });
      expect(
        huggingFaceMobileModelReadyLogLine(result),
        'Hugging Face model ready: ${result.primaryModel.path}',
      );
      expect(
        huggingFaceMobileModelDownloadStart('org/mobile-model').status,
        'Fetching metadata',
      );
      expect(
        huggingFaceMobileModelDownloadCompletion(result).primaryModel?.path,
        result.primaryModel.path,
      );
      expect(
        huggingFaceMobileModelDownloadCompletion(result).logLine,
        'Hugging Face model ready: ${result.primaryModel.path}',
      );
      expect(
        huggingFaceMobileModelDownloadFailure(
          '401 restricted',
          modelId: 'org/mobile-model',
        ).status,
        'Needs Hugging Face access token',
      );
    });

    test(
      'downloads Kaggle archives and selects extracted mobile model',
      () async {
        final archive = _tarGzBytes({
          'nested/model.tflite': [1, 2, 3],
          'tokenizer.json': utf8.encode('{}'),
        });
        final client = KaggleModelClient(
          baseUrl: 'https://example.test',
          httpClient: _RecordingClient((request) {
            return http.StreamedResponse(
              Stream.value(archive),
              200,
              contentLength: archive.length,
            );
          }),
        );
        final dir = await Directory.systemTemp.createTemp(
          'aqli_edge_kaggle_remote_download_',
        );
        addTearDown(() async {
          client.close();
          if (await dir.exists()) {
            await dir.delete(recursive: true);
          }
        });

        final logs = <String>[];
        final result = await downloadKaggleMobileModel(
          client: client,
          handle: 'owner/model/tfLite/mobile',
          filePath: '',
          credentials: 'user:key',
          targetDir: dir,
          format: AqliEdgeModelFormat.litert,
          onLog: logs.add,
        );
        final manifest = await readRemoteModelManifest(dir);

        expect(result.targetFile.path, p.join(dir.path, 'mobile_v1.tar.gz'));
        expect(
          result.primaryModel?.path,
          p.join(dir.path, 'nested/model.tflite'),
        );
        expect(result.manifest, isNotNull);
        expect(manifest?.manifest.selectedArtifact, 'nested/model.tflite');
        expect(kaggleMobileModelCompletionStatus(result), 'Ready');
        expect(
          kaggleMobileModelCompletionLogLine(result),
          'Kaggle model ready: ${result.primaryModel?.path}',
        );
        expect(
          kaggleMobileModelDownloadStart('owner/model/tfLite/mobile').logLine,
          'Downloading Kaggle model: owner/model/tfLite/mobile',
        );
        expect(kaggleMobileModelDownloadCompletion(result).status, 'Ready');
        expect(
          kaggleMobileModelDownloadCompletion(result).primaryModel?.path,
          result.primaryModel?.path,
        );
        expect(
          kaggleMobileModelDownloadFailure(
            '401 unauthorized',
            handle: 'owner/model/tfLite/mobile',
          ).status,
          'Needs Kaggle credentials',
        );
        expect(
          logs,
          containsAll([
            'Extracted Kaggle archive: 2 files',
            'Model manifest written: ${result.manifest?.file.path}',
          ]),
        );
      },
    );
  });
}

class _RecordingClient extends http.BaseClient {
  _RecordingClient(this._handler);

  final FutureOr<http.StreamedResponse> Function(http.BaseRequest request)
  _handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    return Future.value(_handler(request));
  }
}

http.StreamedResponse _jsonResponse(Map<String, Object?> body) {
  final bytes = utf8.encode(jsonEncode(body));
  return http.StreamedResponse(
    Stream.value(bytes),
    200,
    contentLength: bytes.length,
  );
}

List<int> _tarGzBytes(Map<String, List<int>> entries) {
  final tar = <int>[];
  for (final entry in entries.entries) {
    final header = List<int>.filled(512, 0);
    _writeTarString(header, 0, 100, entry.key);
    _writeTarString(header, 100, 8, '0000644');
    _writeTarString(header, 108, 8, '0000000');
    _writeTarString(header, 116, 8, '0000000');
    _writeTarString(
      header,
      124,
      12,
      entry.value.length.toRadixString(8).padLeft(11, '0'),
    );
    _writeTarString(header, 136, 12, '00000000000');
    for (var index = 148; index < 156; index++) {
      header[index] = 32;
    }
    header[156] = 48;
    _writeTarString(header, 257, 6, 'ustar');
    _writeTarString(header, 263, 2, '00');
    final checksum = header.fold<int>(0, (sum, byte) => sum + byte);
    _writeTarString(header, 148, 6, checksum.toRadixString(8).padLeft(6, '0'));
    header[154] = 0;
    header[155] = 32;

    tar.addAll(header);
    tar.addAll(entry.value);
    final padding = (512 - entry.value.length % 512) % 512;
    tar.addAll(List<int>.filled(padding, 0));
  }
  tar.addAll(List<int>.filled(1024, 0));
  return gzip.encode(tar);
}

void _writeTarString(List<int> target, int start, int length, String value) {
  final bytes = latin1.encode(value);
  final count = bytes.length < length ? bytes.length : length;
  target.setRange(start, start + count, bytes.take(count));
}
