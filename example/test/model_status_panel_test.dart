import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/models/example_models.dart';
import 'package:aqli_edge_example/src/widgets/model_status_panel.dart';

import 'test_support/widget_harness.dart';

void main() {
  testWidgets('shows basic model status without local tokenizer duplicate', (
    tester,
  ) async {
    await tester.pumpWidget(
      const WidgetHarness(
        scrollable: true,
        child: ModelStatusPanel(
          modelSource: ModelSource.local,
          modelLabel: 'model.litertlm',
          modelLifecycleSummary:
              'Needs sandbox import: Import sandbox to grant native file access',
          modelPathReadiness:
              'Selected path: model.litertlm (litert); Import sandbox resolves local model and sidecars',
          runTargetSummary: 'Text on litert (native: text)',
          runPreflightSummary: 'Blocked: Import sandbox before running',
          localModelImportDetails: 'Imported from original.litertlm, 2 MB',
          localImportCacheStatus:
              'Local import cache: 1 active, 0 orphaned (2 MB)',
          modelLibraryStatus: '1 saved model: model.litertlm',
          currentModelLibraryStatus: 'Saved: model.litertlm (Local, litert)',
          currentModelLibraryCompatibility:
              'litert | sandbox import | probe ready',
          edgeModelDirectoryStatus: 'Configured: /tmp/edge-models',
          edgeModelDirectoryScanStatus:
              '2 mobile models (1 litert, 1 onnx); selected model.litertlm',
          edgeModelDirectoryScanDetails:
              '1 scan error: /tmp/edge/private: Permission denied',
          edgeModelDirectoryScannedAt: '2026-06-03T01:02:03.000Z',
          remoteCacheStatus: 'Local source',
          tokenizerImportStatus: 'Ready: tokenizer.json',
          nativeFormatReadiness: 'LiteRT supported',
          nativeFormatNextStep: 'Probe a model',
          probingModel: false,
          modelProbeSummary: 'Unchecked',
          warmingModel: false,
          warmModelStatus: 'Idle',
          directFfiCacheStatus:
              'open litert model.litertlm (opens 1, hits 1, releases 0)',
          showAdapterDiagnostics: false,
          adapterSummary: 'hidden',
          modelSegmentSummary: 'hidden',
          decodePlanSummary: 'hidden',
          adapterChecksSummary: 'hidden',
          adapterNextStep: 'hidden',
        ),
      ),
    );

    expect(find.text('model.litertlm'), findsOneWidget);
    expect(
      find.text(
        'Needs sandbox import: Import sandbox to grant native file access',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Selected path: model.litertlm (litert); Import sandbox resolves local model and sidecars',
      ),
      findsOneWidget,
    );
    expect(find.text('Run target'), findsOneWidget);
    expect(find.text('Text on litert (native: text)'), findsOneWidget);
    expect(find.text('Run preflight'), findsOneWidget);
    expect(find.text('Blocked: Import sandbox before running'), findsOneWidget);
    expect(find.text('Imported from original.litertlm, 2 MB'), findsOneWidget);
    expect(
      find.text('Local import cache: 1 active, 0 orphaned (2 MB)'),
      findsOneWidget,
    );
    expect(find.text('1 saved model: model.litertlm'), findsOneWidget);
    expect(find.text('Saved: model.litertlm (Local, litert)'), findsOneWidget);
    expect(find.text('Saved compatibility'), findsOneWidget);
    expect(find.text('litert | sandbox import | probe ready'), findsOneWidget);
    expect(find.text('Edge dir'), findsOneWidget);
    expect(find.text('Configured: /tmp/edge-models'), findsOneWidget);
    expect(find.text('Edge scan'), findsOneWidget);
    expect(
      find.text('2 mobile models (1 litert, 1 onnx); selected model.litertlm'),
      findsOneWidget,
    );
    expect(find.text('Edge scanned at'), findsOneWidget);
    expect(find.text('2026-06-03T01:02:03.000Z'), findsOneWidget);
    expect(find.text('Edge scan details'), findsOneWidget);
    expect(
      find.text('1 scan error: /tmp/edge/private: Permission denied'),
      findsOneWidget,
    );
    expect(find.text('Native operation'), findsOneWidget);
    expect(find.text('LiteRT supported'), findsOneWidget);
    expect(find.text('Direct FFI'), findsOneWidget);
    expect(
      find.text('open litert model.litertlm (opens 1, hits 1, releases 0)'),
      findsOneWidget,
    );
    expect(find.text('Ready: tokenizer.json'), findsNothing);
    expect(find.text('Adapter'), findsNothing);
  });

  testWidgets('shows Hugging Face tokenizer and adapter diagnostics', (
    tester,
  ) async {
    await tester.pumpWidget(
      const WidgetHarness(
        scrollable: true,
        child: ModelStatusPanel(
          modelSource: ModelSource.huggingFace,
          modelLabel: null,
          modelLifecycleSummary: 'Checking: Wait for the native model probe',
          modelPathReadiness: 'Choose, paste, download, or use a saved model',
          runTargetSummary: 'TTS on onnx (native: tts)',
          runPreflightSummary: 'Blocked: Wait for the model check to finish',
          localModelImportDetails: null,
          modelLibraryStatus: 'No saved models',
          currentModelLibraryStatus: 'No model selected',
          remoteCacheStatus: 'Ready from manifest: model.litertlm',
          tokenizerImportStatus: 'Autodetect unavailable',
          nativeFormatReadiness: 'LiteRT linked',
          nativeFormatNextStep: 'Probe a model',
          probingModel: true,
          modelProbeSummary: 'Checking model',
          warmingModel: true,
          warmModelStatus: 'Warming',
          showAdapterDiagnostics: true,
          adapterSummary: 'delegate linked',
          modelSegmentSummary: 'TFL3 segment',
          decodePlanSummary: 'preview decode',
          adapterChecksSummary: 'tokenizer pending',
          adapterNextStep: 'Import tokenizer',
        ),
      ),
    );

    expect(find.text('None'), findsOneWidget);
    expect(
      find.text('Checking: Wait for the native model probe'),
      findsOneWidget,
    );
    expect(
      find.text('Choose, paste, download, or use a saved model'),
      findsOneWidget,
    );
    expect(find.text('No saved models'), findsOneWidget);
    expect(find.text('No model selected'), findsOneWidget);
    expect(find.text('Ready from manifest: model.litertlm'), findsOneWidget);
    expect(find.text('Autodetect unavailable'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNWidgets(2));
    expect(find.text('delegate linked'), findsOneWidget);
    expect(find.text('TFL3 segment'), findsOneWidget);
    expect(find.text('preview decode'), findsOneWidget);
    expect(find.text('tokenizer pending'), findsOneWidget);
    expect(find.text('Import tokenizer'), findsOneWidget);
  });
}
