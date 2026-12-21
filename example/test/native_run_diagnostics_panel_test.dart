import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/runtime/native_run_diagnostics.dart';
import 'package:aqli_edge_example/src/widgets/native_run_diagnostics_panel.dart';

import 'test_support/widget_harness.dart';

void main() {
  testWidgets('renders available native run diagnostics', (tester) async {
    await tester.pumpWidget(
      const WidgetHarness(
        scrollable: true,
        child: NativeRunDiagnosticsPanel(
          diagnostics: NativeRunDiagnostics(
            promptSeed: '9/16 tokens',
            inputPath: '/tmp/frame.png',
            inputPrompt: 'describe this',
            inputStatus: 'image, readable, 4 B',
            inputRecovery: 'Recovered native input is readable after retry',
            promptPreview: 'where is Indonesia',
            generated: '4/6 tokens',
            stopTokens: '106, 1',
            decode: 'compiled=3, invoked=15, logits=1.0 MiB',
            nextCandidates: '1018 "▁Indonesia"@27.50',
            candidates: [
              NativeTokenCandidate(
                tokenId: 1018,
                text: '▁Indonesia',
                logit: 27.5,
              ),
              NativeTokenCandidate(
                tokenId: 38475,
                text: '▁Hungary',
                logit: 26.125,
              ),
            ],
            tokenizer: 'ready (companion-json)',
          ),
        ),
      ),
    );

    expect(find.text('Prompt seed'), findsOneWidget);
    expect(find.text('9/16 tokens'), findsOneWidget);
    expect(find.text('Input path'), findsOneWidget);
    expect(find.text('/tmp/frame.png'), findsOneWidget);
    expect(find.text('Input prompt'), findsOneWidget);
    expect(find.text('describe this'), findsOneWidget);
    expect(find.text('Input'), findsOneWidget);
    expect(find.text('image, readable, 4 B'), findsOneWidget);
    expect(find.text('Input recovery'), findsOneWidget);
    expect(
      find.text('Recovered native input is readable after retry'),
      findsOneWidget,
    );
    expect(find.text('Prompt'), findsOneWidget);
    expect(find.text('where is Indonesia'), findsOneWidget);
    expect(find.text('Generated'), findsOneWidget);
    expect(find.text('4/6 tokens'), findsOneWidget);
    expect(find.text('Stop tokens'), findsOneWidget);
    expect(find.text('106, 1'), findsOneWidget);
    expect(find.text('Decode'), findsOneWidget);
    expect(find.text('compiled=3, invoked=15, logits=1.0 MiB'), findsOneWidget);
    expect(find.text('Next tokens'), findsOneWidget);
    expect(find.text('1018'), findsOneWidget);
    expect(find.text('▁Indonesia'), findsOneWidget);
    expect(find.text('27.50'), findsOneWidget);
    expect(find.text('38475'), findsOneWidget);
    expect(find.text('▁Hungary'), findsOneWidget);
    expect(find.text('26.13'), findsOneWidget);
    expect(find.text('Tokenizer'), findsOneWidget);
    expect(find.text('ready (companion-json)'), findsOneWidget);
  });

  testWidgets('renders string fallback when candidate rows are absent', (
    tester,
  ) async {
    await tester.pumpWidget(
      const WidgetHarness(
        child: NativeRunDiagnosticsPanel(
          diagnostics: NativeRunDiagnostics(
            nextCandidates: '1018 "▁Indonesia"@27.50',
          ),
        ),
      ),
    );

    expect(find.text('Next tokens'), findsOneWidget);
    expect(find.text('1018 "▁Indonesia"@27.50'), findsOneWidget);
  });

  testWidgets('collapses when diagnostics are empty', (tester) async {
    await tester.pumpWidget(
      const WidgetHarness(
        child: NativeRunDiagnosticsPanel(diagnostics: NativeRunDiagnostics()),
      ),
    );

    expect(find.text('Prompt seed'), findsNothing);
    expect(find.text('Generated'), findsNothing);
  });
}
