import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/services/support_bundle_preview.dart';
import 'package:aqli_edge_example/src/widgets/support_bundle_section_scroll_controller.dart';

void main() {
  group('SupportBundleSectionScrollController', () {
    test('creates one stable key per section', () {
      final document = SupportBundlePreviewDocument.fromText(
        'metadata\n'
        '\n'
        '## Runtime\n'
        'ready',
      );
      final controller = SupportBundleSectionScrollController.forSections(
        document.sections,
      );

      expect(controller.sectionKeys, hasLength(2));
      expect(controller.sectionKeys.toSet(), hasLength(2));
    });

    test('ignores invalid indexes and detached sections', () {
      final controller = SupportBundleSectionScrollController(sectionCount: 1);

      expect(() => controller.jumpToSection(-1), returnsNormally);
      expect(() => controller.jumpToSection(1), returnsNormally);
      expect(() => controller.jumpToSection(0), returnsNormally);
    });

    testWidgets('scrolls attached sections into view', (tester) async {
      final controller = SupportBundleSectionScrollController(
        sectionCount: 2,
        duration: Duration.zero,
      );
      final scrollController = ScrollController();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 200,
              child: SingleChildScrollView(
                controller: scrollController,
                child: Column(
                  children: [
                    SizedBox(
                      key: controller.sectionKeys[0],
                      height: 200,
                      child: const Text('First section'),
                    ),
                    SizedBox(
                      key: controller.sectionKeys[1],
                      height: 200,
                      child: const Text('Second section'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      expect(scrollController.offset, 0);

      controller.jumpToSection(1);
      await tester.pumpAndSettle();

      expect(scrollController.offset, greaterThan(0));
    });
  });
}
