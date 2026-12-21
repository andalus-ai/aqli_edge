import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/widgets/model_action_controls.dart';

import 'test_support/model_library_fixtures.dart';
import 'test_support/widget_harness.dart';
import 'test_support/widget_test_helpers.dart';

void main() {
  testWidgets('runs enabled lifecycle actions', (tester) async {
    final controller = testTextController();
    final events = <String>[];
    final savedEntries = testSavedModelEntries();

    await tester.pumpWidget(
      WidgetHarness(
        child: ModelActionControls(
          modelPathController: controller,
          importingLocalModel: false,
          probingModel: false,
          warmingModel: false,
          hasSavedModel: true,
          latestSavedModelLabel: 'saved.litertlm',
          savedModelEntries: savedEntries,
          selectedSavedModelEntry: savedEntries.first,
          hasModelPath: true,
          hasCurrentModelPath: true,
          modelPathInAppSandbox: false,
          hasPendingModelPathChange: false,
          hasPendingModelPathClear: false,
          canReleaseWarmModel: true,
          onUseLatestSavedModel: () => events.add('saved'),
          onUseSavedModel: (entry) => events.add('choose:${entry.label}'),
          onForgetCurrentSavedModel: () => events.add('forget'),
          onCleanMissingSavedModels: () => events.add('clean'),
          onChooseEdgeModelDirectory: () => events.add('choose-edge-dir'),
          onResetEdgeModelDirectory: () => events.add('reset-edge-dir'),
          onSyncEdgeModelDirectory: () => events.add('sync-edge-dir'),
          onCleanLocalModelImports: () => events.add('clean-imports'),
          edgeModelDirectoryConfigured: true,
          edgeModelDirectoryResetAvailable: true,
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

    expect(find.text('saved.litertlm (Hugging Face, litert)'), findsOneWidget);
    expect(find.byType(Wrap), findsNWidgets(2));
    await tester.tap(find.byKey(const Key('saved-model-dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('saved-onnx.onnx (Local, onnx)').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use latest saved'));
    await tester.tap(find.text('Forget current saved'));
    await tester.tap(find.text('Clean missing saved'));
    await tester.tap(find.text('Choose edge dir'));
    await tester.tap(find.text('Reset edge dir'));
    await tester.tap(find.text('Sync edge dir'));
    await tester.tap(find.text('Clean local imports'));
    await tester.tap(find.text('Copy model path'));
    await tester.tap(find.text('Paste model path'));
    await tester.tap(find.text('Import sandbox'));
    await tester.enterText(find.byType(TextField), '/tmp/model.litertlm');
    await tester.tap(find.text('Check model'));
    await tester.tap(find.text('Warm model'));
    await tester.tap(find.text('Release warm model'));
    await tester.tap(find.text('Clear model path'));

    expect(events, [
      'choose:saved-onnx.onnx',
      'saved',
      'forget',
      'clean',
      'choose-edge-dir',
      'reset-edge-dir',
      'sync-edge-dir',
      'clean-imports',
      'copy',
      'paste',
      'import',
      'path:/tmp/model.litertlm',
      'probe',
      'warm',
      'release',
      'clear',
    ]);
  });

  testWidgets('disables local import cleanup when cache has no orphans', (
    tester,
  ) async {
    final controller = testTextController();
    final events = <String>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: ModelActionControls(
          modelPathController: controller,
          importingLocalModel: false,
          probingModel: false,
          warmingModel: false,
          hasSavedModel: false,
          latestSavedModelLabel: null,
          savedModelEntries: const [],
          selectedSavedModelEntry: null,
          hasModelPath: false,
          hasCurrentModelPath: false,
          modelPathInAppSandbox: false,
          hasPendingModelPathChange: false,
          hasPendingModelPathClear: false,
          canReleaseWarmModel: false,
          onUseLatestSavedModel: () {},
          onUseSavedModel: (_) {},
          onForgetCurrentSavedModel: () {},
          onCleanMissingSavedModels: () {},
          onCleanLocalModelImports: () => events.add('clean-imports'),
          canCleanLocalModelImports: false,
          localModelImportCleanupTooltip: 'No orphaned sandbox model imports',
          onModelPathChanged: (_) {},
          onCopyModelPath: () {},
          onPasteModelPath: () {},
          onImportModelToSandbox: () {},
          onApplyModelPath: () {},
          onProbeModel: () {},
          onWarmModel: () {},
          onReleaseWarmModel: () {},
          onClearModelPath: () {},
        ),
      ),
    );

    expect(outlinedButtonEnabled('Clean local imports'), isFalse);
    expect(tooltipMessages(), contains('No orphaned sandbox model imports'));

    await tester.tap(find.text('Clean local imports'));

    expect(events, isEmpty);
  });

  testWidgets('requires current model to be saved before forgetting', (
    tester,
  ) async {
    final controller = testTextController(text: '/tmp/unsaved.litertlm');
    final events = <String>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: ModelActionControls(
          modelPathController: controller,
          importingLocalModel: false,
          probingModel: false,
          warmingModel: false,
          hasSavedModel: true,
          latestSavedModelLabel: 'saved.litertlm',
          savedModelEntries: testSavedModelEntries(),
          selectedSavedModelEntry: null,
          hasModelPath: true,
          hasCurrentModelPath: true,
          modelPathInAppSandbox: false,
          hasPendingModelPathChange: false,
          hasPendingModelPathClear: false,
          canReleaseWarmModel: false,
          onUseLatestSavedModel: () => events.add('latest'),
          onUseSavedModel: (entry) => events.add('choose:${entry.label}'),
          onForgetCurrentSavedModel: () => events.add('forget'),
          onCleanMissingSavedModels: () => events.add('clean'),
          onModelPathChanged: (_) {},
          onCopyModelPath: () => events.add('copy'),
          onPasteModelPath: () => events.add('paste'),
          onImportModelToSandbox: () => events.add('import'),
          onApplyModelPath: () {},
          onProbeModel: () {},
          onWarmModel: () {},
          onReleaseWarmModel: () {},
          onClearModelPath: () {},
        ),
      ),
    );

    expect(outlinedButtonEnabled('Forget current saved'), isFalse);
    expect(outlinedButtonEnabled('Clean missing saved'), isTrue);
    expect(outlinedButtonEnabled('Copy model path'), isTrue);
    expect(outlinedButtonEnabled('Paste model path'), isTrue);
    expect(outlinedButtonEnabled('Import sandbox'), isTrue);
    expect(outlinedButtonEnabled('Apply model path'), isFalse);
    expect(tooltipMessages(), contains('Current model is not saved'));
    expect(tooltipMessages(), contains('No model path changes to apply'));

    await tester.tap(find.text('Copy model path'));
    await tester.tap(find.text('Paste model path'));
    await tester.tap(find.text('Import sandbox'));
    await tester.tap(find.text('Clean missing saved'));
    expect(events, ['copy', 'paste', 'import', 'clean']);
  });

  testWidgets('keeps saved-current actions tied to applied model', (
    tester,
  ) async {
    final controller = testTextController(text: '/tmp/pending.litertlm');
    final events = <String>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: ModelActionControls(
          modelPathController: controller,
          importingLocalModel: false,
          probingModel: false,
          warmingModel: false,
          hasSavedModel: true,
          latestSavedModelLabel: 'saved.litertlm',
          savedModelEntries: testSavedModelEntries(),
          selectedSavedModelEntry: null,
          hasModelPath: true,
          hasCurrentModelPath: false,
          modelPathInAppSandbox: false,
          hasPendingModelPathChange: true,
          hasPendingModelPathClear: false,
          canReleaseWarmModel: false,
          onUseLatestSavedModel: () => events.add('latest'),
          onUseSavedModel: (entry) => events.add('choose:${entry.label}'),
          onForgetCurrentSavedModel: () => events.add('forget'),
          onCleanMissingSavedModels: () => events.add('clean'),
          onModelPathChanged: (_) {},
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

    expect(outlinedButtonEnabled('Forget current saved'), isFalse);
    expect(outlinedButtonEnabled('Use latest saved'), isTrue);
    expect(outlinedButtonEnabled('Clean missing saved'), isTrue);
    expect(outlinedButtonEnabled('Apply model path'), isTrue);
    expect(tooltipMessages(), contains('No current model selected'));

    await tester.tap(find.text('Forget current saved'));
    await tester.tap(find.text('Use latest saved'));
    await tester.tap(find.text('Clean missing saved'));
    await tester.tap(find.text('Apply model path'));

    expect(events, ['latest', 'clean', 'apply']);
  });

  testWidgets('skips sandbox import when model is already imported', (
    tester,
  ) async {
    final controller = testTextController(
      text: '/app/support/aqli_edge/local_models/model.litertlm',
    );
    final events = <String>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: ModelActionControls(
          modelPathController: controller,
          importingLocalModel: false,
          probingModel: false,
          warmingModel: false,
          hasSavedModel: false,
          latestSavedModelLabel: null,
          savedModelEntries: const [],
          selectedSavedModelEntry: null,
          hasModelPath: true,
          hasCurrentModelPath: true,
          modelPathInAppSandbox: true,
          hasPendingModelPathChange: false,
          hasPendingModelPathClear: false,
          canReleaseWarmModel: false,
          onUseLatestSavedModel: () {},
          onUseSavedModel: (_) {},
          onForgetCurrentSavedModel: () {},
          onCleanMissingSavedModels: () {},
          onModelPathChanged: (_) {},
          onCopyModelPath: () => events.add('copy'),
          onPasteModelPath: () => events.add('paste'),
          onImportModelToSandbox: () => events.add('import'),
          onApplyModelPath: () {},
          onProbeModel: () {},
          onWarmModel: () {},
          onReleaseWarmModel: () {},
          onClearModelPath: () {},
        ),
      ),
    );

    expect(outlinedButtonEnabled('Import sandbox'), isFalse);
    expect(tooltipMessages(), contains('Model is already in app sandbox'));

    await tester.tap(find.text('Import sandbox'));
    await tester.tap(find.text('Copy model path'));
    await tester.tap(find.text('Paste model path'));

    expect(events, ['copy', 'paste']);
  });

  testWidgets('labels pending model path clear explicitly', (tester) async {
    final controller = testTextController();
    final events = <String>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: ModelActionControls(
          modelPathController: controller,
          importingLocalModel: false,
          probingModel: false,
          warmingModel: false,
          hasSavedModel: false,
          latestSavedModelLabel: null,
          savedModelEntries: const [],
          selectedSavedModelEntry: null,
          hasModelPath: true,
          hasCurrentModelPath: true,
          modelPathInAppSandbox: false,
          hasPendingModelPathChange: true,
          hasPendingModelPathClear: true,
          canReleaseWarmModel: false,
          onUseLatestSavedModel: () {},
          onUseSavedModel: (_) {},
          onForgetCurrentSavedModel: () {},
          onCleanMissingSavedModels: () {},
          onModelPathChanged: (_) {},
          onCopyModelPath: () {},
          onPasteModelPath: () {},
          onImportModelToSandbox: () {},
          onApplyModelPath: () => events.add('apply'),
          onProbeModel: () {},
          onWarmModel: () {},
          onReleaseWarmModel: () {},
          onClearModelPath: () {},
        ),
      ),
    );

    expect(find.text('Apply clear'), findsOneWidget);
    expect(find.text('Apply model path'), findsNothing);
    expect(outlinedButtonEnabled('Apply clear'), isTrue);
    expect(outlinedButtonEnabled('Copy model path'), isFalse);
    expect(outlinedButtonEnabled('Import sandbox'), isFalse);
    expect(outlinedButtonEnabled('Clear model path'), isFalse);
    expect(tooltipMessages(), contains('Apply model path clear'));
    expect(tooltipMessages(), contains('Model path clear is already pending'));

    await tester.tap(find.text('Copy model path'));
    await tester.tap(find.text('Import sandbox'));
    await tester.tap(find.text('Apply clear'));
    await tester.tap(find.text('Clear model path'));

    expect(events, ['apply']);
  });

  testWidgets('blocks preparation actions until pending path is applied', (
    tester,
  ) async {
    final controller = testTextController(text: '/tmp/pending.litertlm');
    final events = <String>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: ModelActionControls(
          modelPathController: controller,
          importingLocalModel: false,
          probingModel: false,
          warmingModel: false,
          hasSavedModel: false,
          latestSavedModelLabel: null,
          savedModelEntries: const [],
          selectedSavedModelEntry: null,
          hasModelPath: true,
          hasCurrentModelPath: false,
          modelPathInAppSandbox: false,
          hasPendingModelPathChange: true,
          hasPendingModelPathClear: false,
          canReleaseWarmModel: false,
          onUseLatestSavedModel: () {},
          onUseSavedModel: (_) {},
          onForgetCurrentSavedModel: () {},
          onCleanMissingSavedModels: () {},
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
  });

  testWidgets('requires a model path before model preparation actions', (
    tester,
  ) async {
    final controller = testTextController();
    final events = <String>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: ModelActionControls(
          modelPathController: controller,
          importingLocalModel: false,
          probingModel: false,
          warmingModel: false,
          hasSavedModel: false,
          latestSavedModelLabel: null,
          savedModelEntries: const [],
          selectedSavedModelEntry: null,
          hasModelPath: false,
          hasCurrentModelPath: false,
          modelPathInAppSandbox: false,
          hasPendingModelPathChange: false,
          hasPendingModelPathClear: false,
          canReleaseWarmModel: false,
          onUseLatestSavedModel: () {},
          onUseSavedModel: (_) {},
          onForgetCurrentSavedModel: () {},
          onCleanMissingSavedModels: () {},
          onModelPathChanged: (_) {},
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

    expect(outlinedButtonEnabled('Copy model path'), isFalse);
    expect(outlinedButtonEnabled('Import sandbox'), isFalse);
    expect(outlinedButtonEnabled('Apply model path'), isFalse);
    expect(outlinedButtonEnabled('Check model'), isFalse);
    expect(outlinedButtonEnabled('Warm model'), isFalse);
    expect(outlinedButtonEnabled('Clear model path'), isFalse);
    expect(tooltipMessages(), contains('No model path selected'));

    await tester.tap(find.text('Check model'));
    await tester.tap(find.text('Warm model'));
    await tester.tap(find.text('Paste model path'));

    expect(events, ['paste']);
  });

  testWidgets('disables lifecycle actions while busy', (tester) async {
    final controller = testTextController();

    await tester.pumpWidget(
      WidgetHarness(
        child: ModelActionControls(
          modelPathController: controller,
          importingLocalModel: true,
          probingModel: true,
          warmingModel: true,
          hasSavedModel: false,
          latestSavedModelLabel: null,
          savedModelEntries: const [],
          selectedSavedModelEntry: null,
          hasModelPath: false,
          hasCurrentModelPath: false,
          modelPathInAppSandbox: false,
          hasPendingModelPathChange: false,
          hasPendingModelPathClear: false,
          canReleaseWarmModel: false,
          onUseLatestSavedModel: () {},
          onUseSavedModel: (_) {},
          onForgetCurrentSavedModel: () {},
          onCleanMissingSavedModels: () {},
          onModelPathChanged: (_) {},
          onCopyModelPath: () {},
          onPasteModelPath: () {},
          onImportModelToSandbox: () {},
          onApplyModelPath: () {},
          onProbeModel: () {},
          onWarmModel: () {},
          onReleaseWarmModel: () {},
          onClearModelPath: () {},
        ),
      ),
    );

    expect(outlinedButtonEnabled('Use latest saved'), isFalse);
    expect(outlinedButtonEnabled('Forget current saved'), isFalse);
    expect(outlinedButtonEnabled('Clean missing saved'), isFalse);
    expect(outlinedButtonEnabled('Copy model path'), isFalse);
    expect(outlinedButtonEnabled('Paste model path'), isTrue);
    expect(outlinedButtonEnabled('Import sandbox'), isFalse);
    expect(outlinedButtonEnabled('Apply model path'), isFalse);
    expect(outlinedButtonEnabled('Checking model'), isFalse);
    expect(outlinedButtonEnabled('Warming model'), isFalse);
    expect(outlinedButtonEnabled('Release warm model'), isFalse);
    expect(outlinedButtonEnabled('Clear model path'), isFalse);
    expect(tooltipMessages(), contains('local model import is still running'));
    expect(tooltipMessages(), contains('No model path selected'));
  });

  testWidgets('blocks parallel lifecycle actions while probing', (
    tester,
  ) async {
    final controller = testTextController();
    final savedEntries = testSavedModelEntries();

    await tester.pumpWidget(
      WidgetHarness(
        child: ModelActionControls(
          modelPathController: controller,
          importingLocalModel: false,
          probingModel: true,
          warmingModel: false,
          hasSavedModel: true,
          latestSavedModelLabel: 'saved.litertlm',
          savedModelEntries: savedEntries,
          selectedSavedModelEntry: savedEntries.first,
          hasModelPath: true,
          hasCurrentModelPath: true,
          modelPathInAppSandbox: false,
          hasPendingModelPathChange: true,
          hasPendingModelPathClear: false,
          canReleaseWarmModel: true,
          onUseLatestSavedModel: () {},
          onUseSavedModel: (_) {},
          onForgetCurrentSavedModel: () {},
          onCleanMissingSavedModels: () {},
          onModelPathChanged: (_) {},
          onCopyModelPath: () {},
          onPasteModelPath: () {},
          onImportModelToSandbox: () {},
          onApplyModelPath: () {},
          onProbeModel: () {},
          onWarmModel: () {},
          onReleaseWarmModel: () {},
          onClearModelPath: () {},
        ),
      ),
    );

    expect(outlinedButtonEnabled('Use latest saved'), isFalse);
    expect(outlinedButtonEnabled('Forget current saved'), isFalse);
    expect(outlinedButtonEnabled('Clean missing saved'), isFalse);
    expect(outlinedButtonEnabled('Copy model path'), isTrue);
    expect(outlinedButtonEnabled('Paste model path'), isTrue);
    expect(outlinedButtonEnabled('Import sandbox'), isFalse);
    expect(outlinedButtonEnabled('Apply model path'), isFalse);
    expect(outlinedButtonEnabled('Checking model'), isFalse);
    expect(outlinedButtonEnabled('Warm model'), isFalse);
    expect(outlinedButtonEnabled('Release warm model'), isFalse);
    expect(outlinedButtonEnabled('Clear model path'), isTrue);
    expect(tooltipMessages(), contains('model check is still running'));
  });

  testWidgets('blocks parallel lifecycle actions while warming', (
    tester,
  ) async {
    final controller = testTextController();
    final savedEntries = testSavedModelEntries();

    await tester.pumpWidget(
      WidgetHarness(
        child: ModelActionControls(
          modelPathController: controller,
          importingLocalModel: false,
          probingModel: false,
          warmingModel: true,
          hasSavedModel: true,
          latestSavedModelLabel: 'saved.litertlm',
          savedModelEntries: savedEntries,
          selectedSavedModelEntry: savedEntries.first,
          hasModelPath: true,
          hasCurrentModelPath: true,
          modelPathInAppSandbox: false,
          hasPendingModelPathChange: true,
          hasPendingModelPathClear: false,
          canReleaseWarmModel: true,
          onUseLatestSavedModel: () {},
          onUseSavedModel: (_) {},
          onForgetCurrentSavedModel: () {},
          onCleanMissingSavedModels: () {},
          onModelPathChanged: (_) {},
          onCopyModelPath: () {},
          onPasteModelPath: () {},
          onImportModelToSandbox: () {},
          onApplyModelPath: () {},
          onProbeModel: () {},
          onWarmModel: () {},
          onReleaseWarmModel: () {},
          onClearModelPath: () {},
        ),
      ),
    );

    expect(outlinedButtonEnabled('Use latest saved'), isFalse);
    expect(outlinedButtonEnabled('Forget current saved'), isFalse);
    expect(outlinedButtonEnabled('Clean missing saved'), isFalse);
    expect(outlinedButtonEnabled('Copy model path'), isTrue);
    expect(outlinedButtonEnabled('Paste model path'), isTrue);
    expect(outlinedButtonEnabled('Import sandbox'), isFalse);
    expect(outlinedButtonEnabled('Apply model path'), isFalse);
    expect(outlinedButtonEnabled('Check model'), isFalse);
    expect(outlinedButtonEnabled('Warming model'), isFalse);
    expect(outlinedButtonEnabled('Release warm model'), isFalse);
    expect(outlinedButtonEnabled('Clear model path'), isTrue);
    expect(tooltipMessages(), contains('model warm-up is still running'));
  });
}
