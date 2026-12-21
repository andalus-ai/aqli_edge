import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/widgets/model_path_action_controls.dart';

import 'test_support/widget_harness.dart';
import 'test_support/widget_test_helpers.dart';

void main() {
  testWidgets('runs path and lifecycle actions when the path is ready', (
    tester,
  ) async {
    final controller = testTextController(text: '/tmp/model.litertlm');
    final events = <String>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: ModelPathActionControls(
          modelPathController: controller,
          lifecycleBusyReason: null,
          hasModelPath: true,
          modelPathInAppSandbox: false,
          hasPendingModelPathChange: false,
          hasPendingModelPathClear: false,
          probingModel: false,
          warmingModel: false,
          canReleaseWarmModel: true,
          onModelPathChanged: (value) => events.add('path:$value'),
          onCopyModelPath: () => events.add('copy'),
          onPasteModelPath: () => events.add('paste'),
          onImportModelToSandbox: () => events.add('import'),
          onApplyModelPath: () => events.add('apply'),
          onProbeModel: () => events.add('probe'),
          onWarmModel: () => events.add('warm'),
          onReleaseWarmModel: () => events.add('release'),
          onClearModelPath: () => events.add('clear'),
        ),
      ),
    );

    expect(outlinedButtonEnabled('Copy model path'), isTrue);
    expect(outlinedButtonEnabled('Paste model path'), isTrue);
    expect(outlinedButtonEnabled('Import sandbox'), isTrue);
    expect(outlinedButtonEnabled('Apply model path'), isFalse);
    expect(outlinedButtonEnabled('Check model'), isTrue);
    expect(outlinedButtonEnabled('Warm model'), isTrue);
    expect(outlinedButtonEnabled('Release warm model'), isTrue);
    expect(outlinedButtonEnabled('Clear model path'), isTrue);

    await tester.enterText(find.byType(TextField), '/tmp/next.litertlm');
    await tester.tap(find.text('Copy model path'));
    await tester.tap(find.text('Paste model path'));
    await tester.tap(find.text('Import sandbox'));
    await tester.tap(find.text('Apply model path'));
    await tester.tap(find.text('Check model'));
    await tester.tap(find.text('Warm model'));
    await tester.tap(find.text('Release warm model'));
    await tester.tap(find.text('Clear model path'));

    expect(events, [
      'path:/tmp/next.litertlm',
      'copy',
      'paste',
      'import',
      'probe',
      'warm',
      'release',
      'clear',
    ]);
  });

  testWidgets(
    'keeps preparation actions blocked while path changes are pending',
    (tester) async {
      final controller = testTextController(text: '/tmp/model.litertlm');
      final events = <String>[];

      await tester.pumpWidget(
        WidgetHarness(
          child: ModelPathActionControls(
            modelPathController: controller,
            lifecycleBusyReason: null,
            hasModelPath: true,
            modelPathInAppSandbox: false,
            hasPendingModelPathChange: true,
            hasPendingModelPathClear: false,
            probingModel: false,
            warmingModel: false,
            canReleaseWarmModel: false,
            onModelPathChanged: (_) {},
            onCopyModelPath: () {},
            onPasteModelPath: () {},
            onImportModelToSandbox: () {},
            onApplyModelPath: () => events.add('apply'),
            onProbeModel: () => events.add('probe'),
            onWarmModel: () => events.add('warm'),
            onReleaseWarmModel: () {},
            onClearModelPath: () {},
          ),
        ),
      );

      expect(outlinedButtonEnabled('Apply model path'), isTrue);
      expect(outlinedButtonEnabled('Check model'), isFalse);
      expect(outlinedButtonEnabled('Warm model'), isFalse);
      expect(tooltipMessages(), contains('Apply model path changes first'));

      await tester.tap(find.text('Check model'));
      await tester.tap(find.text('Warm model'));
      await tester.tap(find.text('Apply model path'));

      expect(events, ['apply']);
    },
  );
}
