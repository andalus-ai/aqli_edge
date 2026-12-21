import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge/aqli_edge.dart';
import 'package:aqli_edge_example/src/models/example_models.dart';
import 'package:aqli_edge_example/src/widgets/model_source_controls.dart';

import 'test_support/widget_harness.dart';

void main() {
  testWidgets('reports model source and format changes', (tester) async {
    final events = <Object>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: ModelSourceControls(
          modelSource: ModelSource.huggingFace,
          selectedFormat: AqliEdgeModelFormat.litert,
          onModelSourceChanged: events.add,
          onFormatChanged: events.add,
        ),
      ),
    );

    await tester.tap(find.text('Local'));
    await tester.pump();

    final dropdown = tester
        .widget<DropdownButtonFormField<AqliEdgeModelFormat>>(
          find.byType(DropdownButtonFormField<AqliEdgeModelFormat>),
        );
    dropdown.onChanged?.call(AqliEdgeModelFormat.onnx);

    expect(events, [ModelSource.local, AqliEdgeModelFormat.onnx]);
  });

  testWidgets('renders selected labels', (tester) async {
    await tester.pumpWidget(
      const WidgetHarness(
        child: ModelSourceControls(
          modelSource: ModelSource.local,
          selectedFormat: AqliEdgeModelFormat.onnx,
          onModelSourceChanged: _ignoreModelSource,
          onFormatChanged: _ignoreModelFormat,
        ),
      ),
    );

    expect(find.text('Local'), findsOneWidget);
    expect(find.text('Hugging Face'), findsOneWidget);
    expect(find.text('Kaggle'), findsOneWidget);
    expect(find.text('onnx'), findsOneWidget);
  });
}

void _ignoreModelSource(ModelSource source) {}

void _ignoreModelFormat(AqliEdgeModelFormat format) {}
