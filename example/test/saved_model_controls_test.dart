import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/widgets/saved_model_controls.dart';

import 'test_support/model_library_fixtures.dart';
import 'test_support/widget_harness.dart';
import 'test_support/widget_test_helpers.dart';

void main() {
  testWidgets('runs saved model actions when model history is available', (
    tester,
  ) async {
    final entries = testSavedModelEntries();
    final events = <String>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: SavedModelControls(
          lifecycleBusyReason: null,
          hasSavedModel: true,
          latestSavedModelLabel: 'saved.litertlm',
          savedModelEntries: entries,
          selectedSavedModelEntry: entries.first,
          hasCurrentModelPath: true,
          onUseLatestSavedModel: () => events.add('latest'),
          onUseSavedModel: (entry) => events.add('choose:${entry.label}'),
          onForgetCurrentSavedModel: () => events.add('forget'),
          onCleanMissingSavedModels: () => events.add('clean-missing'),
          onChooseEdgeModelDirectory: () => events.add('choose-edge-dir'),
          onResetEdgeModelDirectory: () => events.add('reset-edge-dir'),
          onSyncEdgeModelDirectory: () => events.add('sync-edge-dir'),
          onCleanLocalModelImports: () => events.add('clean-imports'),
          edgeModelDirectoryConfigured: true,
          edgeModelDirectoryResetAvailable: true,
        ),
      ),
    );

    expect(find.text('saved.litertlm (Hugging Face, litert)'), findsOneWidget);
    expect(outlinedButtonEnabled('Use latest saved'), isTrue);
    expect(outlinedButtonEnabled('Forget current saved'), isTrue);
    expect(outlinedButtonEnabled('Clean missing saved'), isTrue);
    expect(outlinedButtonEnabled('Choose edge dir'), isTrue);
    expect(outlinedButtonEnabled('Reset edge dir'), isTrue);
    expect(outlinedButtonEnabled('Sync edge dir'), isTrue);
    expect(outlinedButtonEnabled('Clean local imports'), isTrue);

    await tester.tap(find.byKey(const Key('saved-model-dropdown')));
    await tester.pumpAndSettle();
    expect(find.text('LiteRT models'), findsOneWidget);
    expect(find.text('ONNX models'), findsOneWidget);
    expect(find.text('litert | remote cache | not probed'), findsOneWidget);
    expect(find.text('onnx | direct path | not probed'), findsOneWidget);
    await tester.tap(find.text('saved-onnx.onnx (Local, onnx)').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use latest saved'));
    await tester.tap(find.text('Forget current saved'));
    await tester.tap(find.text('Clean missing saved'));
    await tester.tap(find.text('Choose edge dir'));
    await tester.tap(find.text('Reset edge dir'));
    await tester.tap(find.text('Sync edge dir'));
    await tester.tap(find.text('Clean local imports'));

    expect(events, [
      'choose:saved-onnx.onnx',
      'latest',
      'forget',
      'clean-missing',
      'choose-edge-dir',
      'reset-edge-dir',
      'sync-edge-dir',
      'clean-imports',
    ]);
  });

  testWidgets('blocks saved model actions while lifecycle is busy', (
    tester,
  ) async {
    final entries = testSavedModelEntries();

    await tester.pumpWidget(
      WidgetHarness(
        child: SavedModelControls(
          lifecycleBusyReason: 'model check is still running',
          hasSavedModel: true,
          latestSavedModelLabel: 'saved.litertlm',
          savedModelEntries: entries,
          selectedSavedModelEntry: entries.first,
          hasCurrentModelPath: true,
          onUseLatestSavedModel: () {},
          onUseSavedModel: (_) {},
          onForgetCurrentSavedModel: () {},
          onCleanMissingSavedModels: () {},
          onCleanLocalModelImports: () {},
        ),
      ),
    );

    expect(outlinedButtonEnabled('Use latest saved'), isFalse);
    expect(outlinedButtonEnabled('Forget current saved'), isFalse);
    expect(outlinedButtonEnabled('Clean missing saved'), isFalse);
    expect(outlinedButtonEnabled('Reset edge dir'), isFalse);
    expect(outlinedButtonEnabled('Sync edge dir'), isFalse);
    expect(outlinedButtonEnabled('Clean local imports'), isFalse);
    expect(
      tooltipMessages(),
      everyElement(equals('model check is still running')),
    );
  });

  testWidgets('disables edge directory sync until configured', (tester) async {
    final entries = testSavedModelEntries();
    final events = <String>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: SavedModelControls(
          lifecycleBusyReason: null,
          hasSavedModel: true,
          latestSavedModelLabel: 'saved.litertlm',
          savedModelEntries: entries,
          selectedSavedModelEntry: entries.first,
          hasCurrentModelPath: true,
          onUseLatestSavedModel: () {},
          onUseSavedModel: (_) {},
          onForgetCurrentSavedModel: () {},
          onCleanMissingSavedModels: () {},
          onResetEdgeModelDirectory: () => events.add('reset-edge-dir'),
          onSyncEdgeModelDirectory: () => events.add('sync-edge-dir'),
          edgeModelDirectoryConfigured: false,
        ),
      ),
    );

    expect(outlinedButtonEnabled('Reset edge dir'), isFalse);
    expect(outlinedButtonEnabled('Sync edge dir'), isFalse);
    expect(tooltipMessages(), contains('No selected edge directory override'));
    expect(
      tooltipMessages(),
      contains('Set AQLI_EDGE_DIR to scan edge models'),
    );

    await tester.tap(find.text('Sync edge dir'));

    expect(events, isEmpty);
  });
}
