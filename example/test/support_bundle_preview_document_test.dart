import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/services/support_bundle_preview_document.dart';

void main() {
  group('support bundle preview document', () {
    test('splits preamble and markdown sections', () {
      final document = SupportBundlePreviewDocument.fromText(
        'Aqli Edge support bundle\n'
        'generatedAt: 2026-06-02T03:04:05.000Z\n'
        '\n'
        '## Runtime\n'
        'runtime ready\n'
        '\n'
        '## Model\n'
        'model ready',
      );

      expect(document.sections.map((section) => section.title), [
        'Metadata',
        'Runtime',
        'Model',
      ]);
      expect(document.sectionNamed('runtime')?.body, 'runtime ready');
      expect(document.sectionNamed('missing'), isNull);
    });

    test('keeps empty section text valid', () {
      final document = SupportBundlePreviewDocument.fromText('## Runtime');

      expect(document.sections.single.text, '## Runtime');
    });
  });
}
