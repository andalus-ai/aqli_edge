import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/main.dart';
import 'package:aqli_edge_example/src/services/hugging_face_repositories.dart';

void main() {
  testWidgets('shows Aqli Edge runtime surface', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1000, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const AqliEdgeExampleApp());
    await tester.pump();

    expect(find.text('Aqli Edge'), findsOneWidget);
    expect(find.text('Runtime'), findsOneWidget);
    expect(find.text('Model'), findsOneWidget);
    expect(find.text('Download model'), findsOneWidget);
    expect(find.text('Warm model'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Chat'),
      600,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    expect(find.text('Chat'), findsOneWidget);
    expect(find.text('Run Text', skipOffstage: false), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Activity log'),
      600,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    expect(find.text('Activity log'), findsOneWidget);
  });

  testWidgets('allows typing repository and model paths', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1000, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const AqliEdgeExampleApp());
    await tester.pump();

    await tester.enterText(
      find.widgetWithText(TextField, 'Hugging Face repository'),
      defaultHuggingFaceModelId,
    );
    await tester.pump();
    expect(find.text(defaultHuggingFaceModelId), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Model path'),
      '/tmp/aqli-edge-model.litertlm',
    );
    await tester.pump();
    expect(find.text('/tmp/aqli-edge-model.litertlm'), findsOneWidget);
    expect(
      find.text(
        'Selected path: aqli-edge-model.litertlm (litert); '
        'Import sandbox resolves local model and sidecars',
      ),
      findsOneWidget,
    );
  });

  testWidgets('clears activity logs with visible feedback', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1000, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const AqliEdgeExampleApp());
    await tester.pump();

    await tester.scrollUntilVisible(
      find.text('Activity log'),
      600,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    final copyButton = find.widgetWithIcon(IconButton, Icons.content_copy);
    final clearButton = find.widgetWithIcon(IconButton, Icons.delete_outline);
    expect(tester.widget<IconButton>(copyButton).onPressed, isNotNull);
    expect(tester.widget<IconButton>(clearButton).onPressed, isNotNull);

    await tester.tap(clearButton);
    await tester.pumpAndSettle();

    expect(find.text('Activity log cleared'), findsOneWidget);
    expect(find.text('No logs yet'), findsOneWidget);
  });
}
