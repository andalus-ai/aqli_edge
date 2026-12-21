import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge/aqli_edge.dart';
import 'package:aqli_edge_example/src/widgets/runtime_section.dart';

import 'test_support/widget_harness.dart';

void main() {
  testWidgets('refresh runtime action calls callback when idle', (
    tester,
  ) async {
    var copyCount = 0;
    var refreshCount = 0;

    await tester.pumpWidget(
      WidgetHarness(
        scrollable: true,
        child: RuntimeSection(
          platformVersion: 'macOS test',
          loadingRuntime: false,
          profile: AqliEdgeProfile.mobileDefault,
          nativeInfo: null,
          nativeHealth: null,
          delegates: const [],
          runningNativeSmokeTest: false,
          onRunNativeSmokeTest: () {},
          onCopyRuntimeDiagnostics: () {
            copyCount += 1;
          },
          onRefreshRuntime: () {
            refreshCount += 1;
          },
        ),
      ),
    );

    final refreshButton = find.widgetWithIcon(IconButton, Icons.refresh);
    expect(tester.widget<IconButton>(refreshButton).onPressed, isNotNull);

    await tester.tap(refreshButton);
    await tester.pump();

    expect(refreshCount, 1);
    expect(copyCount, 0);
  });

  testWidgets('copy runtime diagnostics action calls callback when idle', (
    tester,
  ) async {
    var copyCount = 0;

    await tester.pumpWidget(
      WidgetHarness(
        scrollable: true,
        child: RuntimeSection(
          platformVersion: 'macOS test',
          loadingRuntime: false,
          profile: AqliEdgeProfile.mobileDefault,
          nativeInfo: null,
          nativeHealth: null,
          delegates: const [],
          runningNativeSmokeTest: false,
          onRunNativeSmokeTest: () {},
          onCopyRuntimeDiagnostics: () {
            copyCount += 1;
          },
          onRefreshRuntime: () {},
        ),
      ),
    );

    expect(find.byTooltip('Copy redacted runtime diagnostics'), findsOneWidget);
    final copyButton = find.widgetWithIcon(
      IconButton,
      Icons.assignment_outlined,
    );
    expect(tester.widget<IconButton>(copyButton).onPressed, isNotNull);

    await tester.tap(copyButton);
    await tester.pump();

    expect(copyCount, 1);
  });

  testWidgets('native smoke action calls callback when idle', (tester) async {
    var smokeCount = 0;

    await tester.pumpWidget(
      WidgetHarness(
        scrollable: true,
        child: RuntimeSection(
          platformVersion: 'macOS test',
          loadingRuntime: false,
          profile: AqliEdgeProfile.mobileDefault,
          nativeInfo: null,
          nativeHealth: null,
          delegates: const [],
          runningNativeSmokeTest: false,
          onRunNativeSmokeTest: () {
            smokeCount += 1;
          },
          onCopyRuntimeDiagnostics: () {},
          onRefreshRuntime: () {},
        ),
      ),
    );

    final smokeButton = find.widgetWithIcon(
      IconButton,
      Icons.health_and_safety_outlined,
    );
    expect(tester.widget<IconButton>(smokeButton).onPressed, isNotNull);

    await tester.tap(smokeButton);
    await tester.pump();

    expect(smokeCount, 1);
  });

  testWidgets('refresh runtime action is disabled while loading', (
    tester,
  ) async {
    await tester.pumpWidget(
      const WidgetHarness(
        scrollable: true,
        child: RuntimeSection(
          platformVersion: 'macOS test',
          loadingRuntime: true,
          profile: AqliEdgeProfile.mobileDefault,
          nativeInfo: null,
          nativeHealth: null,
          delegates: [],
          runningNativeSmokeTest: false,
          onRunNativeSmokeTest: null,
          onCopyRuntimeDiagnostics: null,
          onRefreshRuntime: null,
        ),
      ),
    );

    final refreshButton = find.widgetWithIcon(IconButton, Icons.refresh);
    final copyButton = find.widgetWithIcon(
      IconButton,
      Icons.assignment_outlined,
    );
    final smokeButton = find.widgetWithIcon(
      IconButton,
      Icons.health_and_safety_outlined,
    );
    expect(tester.widget<IconButton>(refreshButton).onPressed, isNull);
    expect(tester.widget<IconButton>(copyButton).onPressed, isNull);
    expect(tester.widget<IconButton>(smokeButton).onPressed, isNull);
  });

  testWidgets('native smoke action is disabled while smoke is running', (
    tester,
  ) async {
    await tester.pumpWidget(
      const WidgetHarness(
        scrollable: true,
        child: RuntimeSection(
          platformVersion: 'macOS test',
          loadingRuntime: false,
          profile: AqliEdgeProfile.mobileDefault,
          nativeInfo: null,
          nativeHealth: null,
          delegates: [],
          runningNativeSmokeTest: true,
          onRunNativeSmokeTest: null,
          onCopyRuntimeDiagnostics: null,
          onRefreshRuntime: null,
        ),
      ),
    );

    expect(find.byTooltip('Native smoke test already running'), findsOneWidget);
    final smokeButton = find.widgetWithIcon(
      IconButton,
      Icons.health_and_safety_outlined,
    );
    expect(tester.widget<IconButton>(smokeButton).onPressed, isNull);
  });
}
