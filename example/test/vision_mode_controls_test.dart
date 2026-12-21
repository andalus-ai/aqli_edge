import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge_example/src/services/vision_image_files.dart';
import 'package:aqli_edge_example/src/widgets/vision_mode_controls.dart';

import 'test_support/widget_harness.dart';

void main() {
  testWidgets('renders image path controls and generation slider', (
    tester,
  ) async {
    final imagePathController = TextEditingController(text: '/tmp/cup.png');
    addTearDown(imagePathController.dispose);
    final events = <Object>[];

    await tester.pumpWidget(
      WidgetHarness(
        child: VisionModeControls(
          imagePathController: imagePathController,
          imagePathState: const VisionImagePathState(
            path: '/tmp/cup.png',
            status: 'Ready: cup.png',
            blockReason: null,
          ),
          pickingImage: false,
          cleaningImageImports: false,
          canCleanImageImports: true,
          maxGeneratedTokens: 4,
          imageImportCacheStatus: 'Vision image cache: 1 active, 2 old (12 B)',
          onPickImage: () => events.add('pick'),
          onClearImage: () => events.add('clear'),
          onCleanImageImports: () => events.add('clean'),
          onMaxGeneratedTokensChanged: (value) => events.add('change:$value'),
          onMaxGeneratedTokensChangeEnd: (value) => events.add('end:$value'),
        ),
      ),
    );

    expect(find.widgetWithText(TextField, 'Image file'), findsOneWidget);
    expect(find.text('/tmp/cup.png'), findsOneWidget);
    expect(find.text('Ready: cup.png'), findsOneWidget);
    expect(
      find.text('Vision image cache: 1 active, 2 old (12 B)'),
      findsOneWidget,
    );
    expect(find.byType(Slider), findsOneWidget);

    final slider = tester.widget<Slider>(find.byType(Slider));
    slider.onChanged?.call(8.1);
    slider.onChangeEnd?.call(9.2);
    await tester.tap(find.byTooltip('Choose image file'));
    await tester.tap(find.byTooltip('Clean old Vision image imports'));
    await tester.tap(find.byTooltip('Clear image file'));

    expect(events, ['change:8', 'end:9', 'pick', 'clean', 'clear']);
  });
}
