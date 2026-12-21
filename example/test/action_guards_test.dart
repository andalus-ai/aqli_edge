import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/runtime/action_guards.dart';

void main() {
  group('model lifecycle guards', () {
    test('report the active lifecycle action in priority order', () {
      expect(
        modelLifecycleBusyReason(
          importingLocalModel: true,
          probingModel: true,
          warmingModel: true,
        ),
        'local model import is still running',
      );
      expect(
        modelLifecycleBusyReason(
          importingLocalModel: false,
          probingModel: true,
          warmingModel: true,
        ),
        'model check is still running',
      );
      expect(
        modelLifecycleBusyReason(
          importingLocalModel: false,
          probingModel: false,
          warmingModel: true,
        ),
        'model warm-up is still running',
      );
    });

    test('allow lifecycle actions when idle', () {
      expect(
        modelLifecycleBusyReason(
          importingLocalModel: false,
          probingModel: false,
          warmingModel: false,
        ),
        isNull,
      );
    });
  });

  group('remote download guards', () {
    test('report the active remote download action in priority order', () {
      expect(
        remoteDownloadBusyReason(
          downloading: true,
          pickingDownloadDirectory: true,
        ),
        'model download is still running',
      );
      expect(
        remoteDownloadBusyReason(
          downloading: false,
          pickingDownloadDirectory: true,
        ),
        'download directory picker is already open',
      );
    });

    test('allow remote download actions when idle', () {
      expect(
        remoteDownloadBusyReason(
          downloading: false,
          pickingDownloadDirectory: false,
        ),
        isNull,
      );
    });
  });

  test('formats ignored action log lines', () {
    expect(
      ignoredActionLogLine(
        action: 'Warm model',
        reason: 'model check is still running',
      ),
      'Warm model ignored: model check is still running',
    );
  });
}
