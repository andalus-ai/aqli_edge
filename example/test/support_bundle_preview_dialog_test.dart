import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/widgets/support_bundle_preview_dialog.dart';

import 'test_support/widget_harness.dart';

void main() {
  testWidgets('shows redacted support bundle text and actions', (tester) async {
    var copyCount = 0;
    final copiedSections = <String>[];
    final copiedSectionTexts = <String>[];
    var saveCount = 0;
    final savedSections = <String>[];
    final savedSectionTexts = <String>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: SupportBundlePreviewDialog(
          bundleText:
              'Aqli Edge support bundle\n'
              'generatedAt: 2026-06-02T03:04:05.000Z\n'
              'redacted: true\n'
              'api_key=[redacted]\n'
              '\n'
              '## Runtime\n'
              'runtime ready\n'
              'capabilities: 1 ready; 5 blocked; ready=onnx/tts; '
              'blocked=litert/text,litert/tts,litert/stt,onnx/text,onnx/stt '
              '(6 total)\n'
              'capabilityNext: litert/text: Replace invalid LiteRT native '
              'library libtensorflowlite_c.dylib, then rerun '
              './scripts/run-build-mobile.sh\n'
              '\n'
              '## Native smoke\n'
              'summary: Passed: native runtime and model readiness\n'
              'status: passed\n'
              'next: Run selected model\n'
              'target: litert/text memory bridge\n'
              '\n'
              '## Model\n'
              'model ready\n'
              'nativeNext: Probe a model; adapter diagnostics will show '
              'remaining LiteRT work\n'
              'adapterNext: Import sandbox to grant native file access\n'
              '\n'
              '## Chat diagnostics\n'
              'runMode: STT\n'
              'sttAudioBlockReason: Import selected audio into app storage\n'
              'visionImageBlockReason: Select a readable image again\n'
              'runCanRun: false\n'
              'runBlockReason: Apply model path changes before running',
          onCopy: () {
            copyCount += 1;
          },
          onCopySection: (title, sectionText) {
            copiedSections.add(title);
            copiedSectionTexts.add(sectionText);
          },
          onSave: () {
            saveCount += 1;
          },
          onSaveSection: (title, sectionText) {
            savedSections.add(title);
            savedSectionTexts.add(sectionText);
          },
        ),
      ),
    );

    expect(find.text('Redacted support bundle'), findsOneWidget);
    expect(
      find.textContaining('Generated: 2026-06-02T03:04:05.000Z'),
      findsOneWidget,
    );
    expect(find.textContaining('Lines: 27'), findsOneWidget);
    expect(find.textContaining('Size:'), findsOneWidget);
    expect(
      find.byTooltip(
        'Readiness: runtime blocked | model needs work | chat blocked',
      ),
      findsOneWidget,
    );
    expect(find.text('runtime blocked'), findsOneWidget);
    expect(find.text('model needs work'), findsOneWidget);
    expect(find.text('chat blocked'), findsOneWidget);
    expect(find.byIcon(Icons.error), findsNWidgets(2));
    expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
    expect(
      find.text(
        'Triage: 8 actions need attention | 1 warning | 1 status item | 1 note',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Start with: Capability next: litert/text: Replace invalid LiteRT '
        'native library libtensorflowlite_c.dylib, then rerun '
        './scripts/run-build-mobile.sh',
      ),
      findsOneWidget,
    );
    expect(find.text('Next actions (8 items)'), findsOneWidget);
    expect(find.text('Warnings (1 item)'), findsOneWidget);
    expect(find.text('Status (1 item)'), findsOneWidget);
    expect(find.text('Notes (1 item)'), findsOneWidget);
    expect(
      find.text(
        'Capabilities: 1 ready; 5 blocked; ready=onnx/tts; '
        'blocked=litert/text,litert/tts,litert/stt,onnx/text,onnx/stt '
        '(6 total)',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Capability next: litert/text: Replace invalid LiteRT native '
        'library libtensorflowlite_c.dylib, then rerun '
        './scripts/run-build-mobile.sh',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Model native next: Probe a model; adapter diagnostics will show '
        'remaining LiteRT work',
      ),
      findsOneWidget,
    );
    expect(
      find.text('Adapter next: Import sandbox to grant native file access'),
      findsOneWidget,
    );
    expect(find.text('Chat run: STT blocked'), findsOneWidget);
    expect(
      find.text('Chat next: Apply model path changes before running'),
      findsOneWidget,
    );
    expect(
      find.text('STT audio next: Import selected audio into app storage'),
      findsOneWidget,
    );
    expect(
      find.text('Vision image next: Select a readable image again'),
      findsOneWidget,
    );
    expect(find.text('Native smoke status: passed'), findsOneWidget);
    expect(find.text('Native smoke next: Run selected model'), findsOneWidget);
    expect(
      find.text('Native smoke: Passed: native runtime and model readiness'),
      findsOneWidget,
    );
    expect(find.widgetWithText(ActionChip, 'Metadata'), findsOneWidget);
    expect(find.widgetWithText(ActionChip, 'Runtime'), findsOneWidget);
    expect(find.widgetWithText(ActionChip, 'Native smoke'), findsOneWidget);
    expect(find.widgetWithText(ActionChip, 'Model'), findsOneWidget);
    expect(find.widgetWithText(ActionChip, 'Chat diagnostics'), findsOneWidget);
    expect(find.textContaining('Aqli Edge support bundle'), findsOneWidget);
    expect(find.textContaining('api_key=[redacted]'), findsOneWidget);
    expect(find.text('## Metadata'), findsOneWidget);
    expect(find.text('## Runtime'), findsOneWidget);

    await tester.tap(find.widgetWithText(ActionChip, 'Runtime'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Copy Runtime section'));
    expect(copiedSections, ['Runtime']);
    expect(copiedSectionTexts, [
      '## Runtime\n'
          'runtime ready\n'
          'capabilities: 1 ready; 5 blocked; ready=onnx/tts; '
          'blocked=litert/text,litert/tts,litert/stt,onnx/text,onnx/stt '
          '(6 total)\n'
          'capabilityNext: litert/text: Replace invalid LiteRT native '
          'library libtensorflowlite_c.dylib, then rerun '
          './scripts/run-build-mobile.sh',
    ]);

    await tester.tap(find.widgetWithText(ActionChip, 'Native smoke'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Copy Native smoke section'));
    expect(copiedSections, ['Runtime', 'Native smoke']);
    expect(
      copiedSectionTexts.last,
      '## Native smoke\n'
      'summary: Passed: native runtime and model readiness\n'
      'status: passed\n'
      'next: Run selected model\n'
      'target: litert/text memory bridge',
    );

    await tester.tap(find.widgetWithText(ActionChip, 'Model'));
    await tester.pumpAndSettle();
    expect(find.text('## Model'), findsOneWidget);

    await tester.tap(find.byTooltip('Save Model section'));
    expect(savedSections, ['Model']);
    expect(savedSectionTexts, [
      '## Model\n'
          'model ready\n'
          'nativeNext: Probe a model; adapter diagnostics will show '
          'remaining LiteRT work\n'
          'adapterNext: Import sandbox to grant native file access',
    ]);

    await tester.tap(find.widgetWithText(ActionChip, 'Chat diagnostics'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Copy Chat diagnostics section'));
    expect(copiedSections, ['Runtime', 'Native smoke', 'Chat diagnostics']);
    expect(
      copiedSectionTexts.last,
      '## Chat diagnostics\n'
      'runMode: STT\n'
      'sttAudioBlockReason: Import selected audio into app storage\n'
      'visionImageBlockReason: Select a readable image again\n'
      'runCanRun: false\n'
      'runBlockReason: Apply model path changes before running',
    );

    await tester.tap(find.widgetWithText(ActionChip, 'Metadata'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Copy Metadata section'));
    expect(copiedSections, [
      'Runtime',
      'Native smoke',
      'Chat diagnostics',
      'Metadata',
    ]);
    expect(
      copiedSectionTexts.last,
      '## Metadata\n'
      'Aqli Edge support bundle\n'
      'generatedAt: 2026-06-02T03:04:05.000Z\n'
      'redacted: true\n'
      'api_key=[redacted]',
    );

    await tester.tap(find.byTooltip('Save Metadata section'));
    expect(savedSections, ['Model', 'Metadata']);
    expect(savedSectionTexts.last, copiedSectionTexts.last);

    await tester.tap(find.text('Copy redacted'));
    expect(copyCount, 1);

    await tester.tap(find.text('Save redacted'));
    expect(saveCount, 1);

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
  });

  testWidgets('opens through showSupportBundlePreviewDialog helper', (
    tester,
  ) async {
    var copyCount = 0;
    var saveCount = 0;

    await tester.pumpWidget(
      WidgetHarness(
        child: Builder(
          builder: (context) {
            return TextButton(
              onPressed: () {
                showSupportBundlePreviewDialog(
                  context: context,
                  bundleText: 'redacted: true',
                  onCopy: () {
                    copyCount += 1;
                  },
                  onSave: () {
                    saveCount += 1;
                  },
                );
              },
              child: const Text('Preview'),
            );
          },
        ),
      ),
    );

    await tester.tap(find.text('Preview'));
    await tester.pumpAndSettle();

    expect(find.text('Redacted support bundle'), findsOneWidget);
    expect(find.textContaining('Generated: unknown'), findsOneWidget);
    expect(find.textContaining('Lines: 1'), findsOneWidget);
    expect(find.textContaining('Size: 14 B'), findsOneWidget);
    expect(find.widgetWithText(ActionChip, 'Metadata'), findsOneWidget);
    expect(find.text('## Metadata'), findsOneWidget);
    expect(find.textContaining('redacted: true'), findsOneWidget);

    await tester.tap(find.text('Copy redacted'));
    expect(copyCount, 1);

    await tester.tap(find.text('Save redacted'));
    expect(saveCount, 1);
  });

  testWidgets('shows standalone triage section details', (tester) async {
    final copiedSections = <String>[];
    final copiedSectionTexts = <String>[];
    final savedSections = <String>[];
    final savedSectionTexts = <String>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: SupportBundlePreviewDialog(
          bundleText:
              '## Triage\n'
              'summary: Triage: 1 action needs attention | 1 warning\n'
              'first: Start with: Fix runtime packaging\n'
              'counts: actions=1 warnings=1 status=0 notes=0\n'
              'actions: 1 item\n'
              'actions[1]: Fix runtime packaging\n'
              'warnings: 1 item\n'
              'warnings[1]: Capabilities: 1 ready; 2 blocked',
          onCopySection: (title, sectionText) {
            copiedSections.add(title);
            copiedSectionTexts.add(sectionText);
          },
          onSaveSection: (title, sectionText) {
            savedSections.add(title);
            savedSectionTexts.add(sectionText);
          },
        ),
      ),
    );

    expect(
      find.text('Triage: 1 action needs attention | 1 warning'),
      findsOneWidget,
    );
    expect(find.text('Start with: Fix runtime packaging'), findsOneWidget);
    expect(find.text('Next actions (1 item)'), findsOneWidget);
    expect(find.text('Warnings (1 item)'), findsOneWidget);
    expect(find.text('Fix runtime packaging'), findsOneWidget);
    expect(find.text('Capabilities: 1 ready; 2 blocked'), findsOneWidget);
    expect(find.text('Copy triage'), findsOneWidget);
    expect(find.text('Save triage'), findsOneWidget);
    expect(find.widgetWithText(ActionChip, 'Triage'), findsOneWidget);
    expect(find.text('## Triage'), findsOneWidget);

    await tester.tap(find.text('Copy triage'));
    expect(copiedSections, ['Triage']);
    expect(copiedSectionTexts.single, startsWith('## Triage\n'));
    expect(
      copiedSectionTexts.single,
      contains('actions[1]: Fix runtime packaging'),
    );

    await tester.tap(find.text('Save triage'));
    expect(savedSections, ['Triage']);
    expect(savedSectionTexts, copiedSectionTexts);
  });

  testWidgets('shows detailed native smoke blockers in summary', (
    tester,
  ) async {
    await tester.pumpWidget(
      WidgetHarness(
        child: SupportBundlePreviewDialog(
          bundleText:
              '## Native smoke\n'
              'summary: Failed: runtime ready but model blocked\n'
              'status: needs-attention\n'
              'next: Resolve the blocked action, then rerun native smoke test\n'
              'runtimeNext: Run the mobile builder with litert enabled\n'
              'readinessNext: Import selected model into app storage\n'
              'error: LiteRT-LM container scan failed',
        ),
      ),
    );

    expect(
      find.text('Triage: 4 actions need attention | 1 warning | 1 note'),
      findsOneWidget,
    );
    expect(find.text('Warnings (1 item)'), findsOneWidget);
    expect(find.text('Native smoke status: needs attention'), findsOneWidget);
    expect(
      find.text(
        'Start with: Native smoke runtime next: Run the mobile builder with '
        'litert enabled',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Native smoke runtime next: Run the mobile builder with litert enabled',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Native smoke readiness next: Import selected model into app storage',
      ),
      findsOneWidget,
    );
    expect(
      find.text('Native smoke error: LiteRT-LM container scan failed'),
      findsOneWidget,
    );
  });

  testWidgets('surfaces warning-only capability summary as first review item', (
    tester,
  ) async {
    await tester.pumpWidget(
      WidgetHarness(
        child: SupportBundlePreviewDialog(
          bundleText:
              '## Runtime\n'
              'runtime ready\n'
              'capabilities: 1 ready; 5 blocked; ready=onnx/tts; '
              'blocked=litert/text,litert/tts,litert/stt,onnx/text,onnx/stt '
              '(6 total)',
        ),
      ),
    );

    expect(
      find.text('Triage: No actions need attention | 1 warning'),
      findsOneWidget,
    );
    expect(
      find.text(
        'Review first: Capabilities: 1 ready; 5 blocked; ready=onnx/tts; '
        'blocked=litert/text,litert/tts,litert/stt,onnx/text,onnx/stt '
        '(6 total)',
      ),
      findsOneWidget,
    );
    expect(find.text('Warnings (1 item)'), findsOneWidget);
    expect(find.text('Next actions (1 item)'), findsNothing);
    expect(find.textContaining('Start with:'), findsNothing);
  });
}
