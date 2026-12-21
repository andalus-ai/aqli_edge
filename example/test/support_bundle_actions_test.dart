import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/services/support_bundle.dart';
import 'package:aqli_edge_example/src/services/support_bundle_actions.dart';

void main() {
  test(
    'copies support bundle text through injected clipboard writer',
    () async {
      String? copied;

      final result = await copySupportBundleToClipboard(
        'bundle text',
        writeClipboard: (text) async {
          copied = text;
        },
      );

      expect(copied, 'bundle text');
      expect(result.status, SupportBundleActionStatus.completed);
      expect(result.completed, isTrue);
      expect(result.logMessage, supportBundleCopiedMessage);
      expect(result.feedbackMessage, supportBundleCopiedMessage);
    },
  );

  test('reports support bundle section copy failures', () async {
    final result = await copySupportBundleSectionToClipboard(
      title: 'Triage',
      sectionText: 'section text',
      writeClipboard: (_) async {
        throw StateError('clipboard unavailable');
      },
    );

    expect(result.status, SupportBundleActionStatus.failed);
    expect(result.completed, isFalse);
    expect(
      result.logMessage,
      'Support bundle section copy failed (Triage): '
      'Bad state: clipboard unavailable',
    );
    expect(result.feedbackMessage, supportBundleSectionCopyFailedMessage);
  });

  test(
    'saves support bundle text through injected picker and writer',
    () async {
      String? suggestedName;
      String? writtenPath;
      String? writtenText;

      final result = await saveSupportBundleToFile(
        'bundle text',
        pickSavePath: (name) async {
          suggestedName = name;
          return '/tmp/aqli-edge-support.txt';
        },
        writeFile: (path, text) async {
          writtenPath = path;
          writtenText = text;
        },
      );

      expect(suggestedName, startsWith('aqli-edge-support-'));
      expect(writtenPath, '/tmp/aqli-edge-support.txt');
      expect(writtenText, 'bundle text');
      expect(result.status, SupportBundleActionStatus.completed);
      expect(
        result.logMessage,
        '$supportBundleSavedMessage: /tmp/aqli-edge-support.txt',
      );
      expect(result.feedbackMessage, supportBundleSavedMessage);
    },
  );

  test('reports support bundle save cancellation', () async {
    var wroteFile = false;

    final result = await saveSupportBundleToFile(
      'bundle text',
      pickSavePath: (_) async => null,
      writeFile: (_, _) async {
        wroteFile = true;
      },
    );

    expect(wroteFile, isFalse);
    expect(result.status, SupportBundleActionStatus.cancelled);
    expect(result.logMessage, supportBundleSaveCancelledMessage);
    expect(result.feedbackMessage, supportBundleSaveCancelledMessage);
  });

  test('saves support bundle sections with section filenames', () async {
    String? suggestedName;
    String? writtenPath;
    String? writtenText;

    final result = await saveSupportBundleSectionToFile(
      title: 'Native smoke',
      sectionText: 'section text',
      pickSavePath: (name) async {
        suggestedName = name;
        return '/tmp/aqli-edge-support-native-smoke.txt';
      },
      writeFile: (path, text) async {
        writtenPath = path;
        writtenText = text;
      },
    );

    expect(suggestedName, startsWith('aqli-edge-support-native-smoke-'));
    expect(writtenPath, '/tmp/aqli-edge-support-native-smoke.txt');
    expect(writtenText, 'section text');
    expect(result.status, SupportBundleActionStatus.completed);
    expect(
      result.logMessage,
      '$supportBundleSectionSavedMessage: Native smoke -> '
      '/tmp/aqli-edge-support-native-smoke.txt',
    );
    expect(result.feedbackMessage, supportBundleSectionSavedMessage);
  });

  test('reports support bundle section save failures', () async {
    final result = await saveSupportBundleSectionToFile(
      title: 'Model',
      sectionText: 'section text',
      pickSavePath: (_) async => '/tmp/model.txt',
      writeFile: (_, _) async {
        throw StateError('disk unavailable');
      },
    );

    expect(result.status, SupportBundleActionStatus.failed);
    expect(
      result.logMessage,
      'Support bundle section save failed (Model): '
      'Bad state: disk unavailable',
    );
    expect(result.feedbackMessage, supportBundleSectionSaveFailedMessage);
  });
}
