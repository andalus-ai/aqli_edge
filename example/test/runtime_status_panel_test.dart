import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge/aqli_edge.dart';
import 'package:aqli_edge_example/src/widgets/runtime_status_panel.dart';

import 'test_support/widget_harness.dart';

void main() {
  testWidgets('shows loading and empty delegate states', (tester) async {
    await tester.pumpWidget(
      const WidgetHarness(
        scrollable: true,
        child: RuntimeStatusPanel(
          platformVersion: 'macOS test',
          loadingRuntime: true,
          profile: AqliEdgeProfile(
            formats: {AqliEdgeModelFormat.litert},
            features: {AqliEdgeFeature.text},
          ),
          nativeInfo: null,
          nativeHealth: null,
          delegates: [],
        ),
      ),
    );

    expect(find.text('macOS test'), findsOneWidget);
    expect(find.text('Loading'), findsNWidgets(2));
    expect(find.text('litert'), findsOneWidget);
    expect(find.text('text'), findsOneWidget);
    expect(find.text('not run'), findsOneWidget);
    expect(find.text('None reported'), findsOneWidget);
  });

  testWidgets('shows native runtime diagnostics and delegates', (tester) async {
    await tester.pumpWidget(
      const WidgetHarness(
        scrollable: true,
        child: RuntimeStatusPanel(
          platformVersion: 'macOS test',
          loadingRuntime: false,
          profile: AqliEdgeProfile(
            formats: {AqliEdgeModelFormat.litert, AqliEdgeModelFormat.onnx},
            features: {AqliEdgeFeature.text, AqliEdgeFeature.textToSpeech},
          ),
          nativeInfo: AqliEdgeNativeRuntimeInfo(
            runtime: 'aqli_edge_native',
            version: '0.1.0',
            host: 'darwin-arm64',
            buildProfile: 'snapshot',
            libraryPath: '/tmp/libaqli_edge_runtime.dylib',
            headerPath: '/tmp/aqli_edge_runtime.h',
            formats: {AqliEdgeModelFormat.litert, AqliEdgeModelFormat.onnx},
            features: {AqliEdgeFeature.text, AqliEdgeFeature.textToSpeech},
            runtimeExportsVerified: true,
            runtimeExportSymbolCount: 18,
            macosDeploymentTarget: '14.0',
            litertRuntimeLinked: true,
            onnxRuntimeLinked: true,
            androidBridgeRuntimePackaged: true,
            androidRuntimeExportsVerified: true,
            androidRuntimeExportLibraryCount: 1,
            androidAbis: ['arm64-v8a'],
            androidPlatform: 'android-24',
            androidLiteRtRuntimePackaged: true,
            invalidNativeLibraries: [
              AqliEdgeInvalidNativeLibrary(
                label: 'LiteRT',
                path: '/tmp/libtensorflowlite_c.dylib',
                kind: 'HTML document text',
              ),
            ],
            optionalInvalidNativeLibraries: [
              AqliEdgeInvalidNativeLibrary(
                label: 'ONNX',
                path: '/tmp/libonnxruntime.dylib',
                kind: 'placeholder',
              ),
            ],
            ffiModelCache: AqliEdgeNativeModelCacheInfo(
              hasOpenModel: true,
              format: 'litert',
              modelPath: '/tmp/models/gemma-4-E2B-it.litertlm',
              openCount: 1,
              cacheHitCount: 2,
            ),
          ),
          nativeHealth: AqliEdgeNativeRuntimeHealth(
            info: AqliEdgeNativeRuntimeInfo(
              runtime: 'aqli_edge_native',
              version: '0.1.0',
              host: 'darwin-arm64',
              buildProfile: 'snapshot',
              libraryPath: '/tmp/libaqli_edge_runtime.dylib',
              headerPath: '/tmp/aqli_edge_runtime.h',
              formats: {AqliEdgeModelFormat.litert, AqliEdgeModelFormat.onnx},
              features: {AqliEdgeFeature.text, AqliEdgeFeature.textToSpeech},
              runtimeExportsVerified: true,
              runtimeExportSymbolCount: 18,
              macosDeploymentTarget: '14.0',
              litertRuntimeLinked: true,
              onnxRuntimeLinked: true,
              androidLiteRtRuntimePackaged: true,
              invalidNativeLibraries: [
                AqliEdgeInvalidNativeLibrary(
                  label: 'LiteRT',
                  path: '/tmp/libtensorflowlite_c.dylib',
                  kind: 'HTML document text',
                ),
              ],
              optionalInvalidNativeLibraries: [
                AqliEdgeInvalidNativeLibrary(
                  label: 'ONNX',
                  path: '/tmp/libonnxruntime.dylib',
                  kind: 'placeholder',
                ),
              ],
            ),
            delegates: [
              AqliEdgeNativeDelegate(
                name: 'aqli-litert-native',
                kind: 'litert',
                format: 'litert',
                linked: true,
                runnable: false,
                message: 'linked',
              ),
              AqliEdgeNativeDelegate(
                name: 'aqli-onnx-native',
                kind: 'onnx',
                format: 'onnx',
                linked: true,
                runnable: true,
                message: 'runnable',
              ),
            ],
          ),
          delegates: [
            AqliEdgeNativeDelegate(
              name: 'aqli-litert-native',
              kind: 'litert',
              format: 'litert',
              linked: true,
              runnable: false,
              message: 'linked',
            ),
            AqliEdgeNativeDelegate(
              name: 'aqli-onnx-native',
              kind: 'onnx',
              format: 'onnx',
              linked: true,
              runnable: true,
              message: 'runnable',
            ),
          ],
        ),
      ),
    );

    expect(find.text('aqli_edge_native 0.1.0'), findsOneWidget);
    expect(find.text('snapshot on darwin-arm64'), findsOneWidget);
    expect(find.text('Direct FFI cache'), findsOneWidget);
    expect(
      find.text(
        'open litert gemma-4-E2B-it.litertlm (opens 1, hits 2, releases 0)',
      ),
      findsOneWidget,
    );
    expect(find.text('Ready: native model lifecycle'), findsOneWidget);
    expect(
      find.text(
        'Replace invalid LiteRT native library libtensorflowlite_c.dylib, then rerun ./scripts/run-build-mobile.sh',
      ),
      findsOneWidget,
    );
    expect(
      find.text('bridge ready, lifecycle ready, text blocked, smoke blocked'),
      findsOneWidget,
    );
    expect(find.text('Capabilities'), findsOneWidget);
    expect(
      find.text(
        '1 ready; 9 blocked; ready=onnx/tts; '
        'blocked=litert/text,litert/tts,litert/stt,litert/vision,'
        'litert/image-segmentation,onnx/text,onnx/stt,onnx/vision,'
        'onnx/image-segmentation (10 total)',
      ),
      findsOneWidget,
    );
    expect(find.text('Capability next'), findsOneWidget);
    expect(
      find.text(
        'litert/text: Replace invalid LiteRT native library '
        'libtensorflowlite_c.dylib, then rerun ./scripts/run-build-mobile.sh',
      ),
      findsOneWidget,
    );
    expect(find.text('Capability litert/text'), findsOneWidget);
    expect(find.text('Capability onnx/tts'), findsOneWidget);
    expect(
      find.textContaining(
        'blocked: Replace invalid LiteRT native library '
        'libtensorflowlite_c.dylib',
      ),
      findsWidgets,
    );
    expect(find.textContaining('ready: ONNX supported'), findsWidgets);
    expect(find.text('18 symbols verified'), findsOneWidget);
    expect(find.text('14.0'), findsOneWidget);
    expect(
      find.text(
        'LiteRT linked, text not runnable; ONNX linked, text not runnable',
      ),
      findsOneWidget,
    );
    expect(
      find.text('bridge packaged, LiteRT packaged, ONNX missing'),
      findsOneWidget,
    );
    expect(find.text('android-24, arm64-v8a, exports ready'), findsOneWidget);
    expect(
      find.text(
        'text enabled, tts enabled, stt missing, vision missing, '
        'image segmentation missing',
      ),
      findsOneWidget,
    );
    expect(
      find.text('LiteRT libtensorflowlite_c.dylib (HTML document text)'),
      findsOneWidget,
    );
    expect(
      find.text('ONNX libonnxruntime.dylib (placeholder)'),
      findsOneWidget,
    );
    expect(
      find.text(
        'tokenizer.json, tokenizer_config.json, special_tokens_map.json, '
        'generation_config.json, config.json',
      ),
      findsOneWidget,
    );
    expect(
      find.text('aqli-litert-native: linked/not runnable (linked)'),
      findsOneWidget,
    );
    expect(find.text('aqli-onnx-native: runnable (runnable)'), findsOneWidget);
  });

  testWidgets('shows native smoke result rows', (tester) async {
    const request = AqliEdgeTextRequest(prompt: 'hello');
    final health = _linkedHealth();
    final readiness = health.info
        .operationRequestContractFor(request, health.delegates)
        .readinessWithProbe(null);
    final smoke = AqliEdgeNativeSmokeTestResult(
      health: health,
      request: request,
      runRequested: false,
      readiness: readiness,
    );

    await tester.pumpWidget(
      WidgetHarness(
        scrollable: true,
        child: RuntimeStatusPanel(
          platformVersion: 'macOS test',
          loadingRuntime: false,
          profile: const AqliEdgeProfile(
            formats: {AqliEdgeModelFormat.litert},
            features: {AqliEdgeFeature.text},
          ),
          nativeInfo: health.info,
          nativeHealth: health,
          delegates: health.delegates,
          nativeSmokeTest: smoke,
        ),
      ),
    );

    expect(
      find.text('Passed: native runtime and model readiness'),
      findsOneWidget,
    );
    expect(
      find.text(
        '1 ready; 9 blocked; ready=litert/text; '
        'blocked=litert/tts,litert/stt,litert/vision,'
        'litert/image-segmentation,onnx/text,onnx/tts,onnx/stt,'
        'onnx/vision,onnx/image-segmentation (10 total)',
      ),
      findsOneWidget,
    );
    expect(
      find.text('litert/tts: Run the mobile builder with tts enabled'),
      findsOneWidget,
    );
    expect(find.text('Capability litert/text'), findsOneWidget);
    expect(find.textContaining('ready: LiteRT supported'), findsWidgets);
    expect(find.text('litert/text memory bridge'), findsOneWidget);
    expect(find.text('Native smoke passed'), findsOneWidget);
    expect(find.text('passed'), findsOneWidget);
  });

  testWidgets('shows native smoke running and blocked states', (tester) async {
    await tester.pumpWidget(
      const WidgetHarness(
        scrollable: true,
        child: RuntimeStatusPanel(
          platformVersion: 'macOS test',
          loadingRuntime: false,
          profile: AqliEdgeProfile(
            formats: {AqliEdgeModelFormat.litert},
            features: {AqliEdgeFeature.text},
          ),
          nativeInfo: null,
          nativeHealth: null,
          delegates: [],
          runningNativeSmokeTest: true,
        ),
      ),
    );

    expect(find.text('Running native smoke test'), findsOneWidget);
    expect(find.text('running'), findsOneWidget);

    await tester.pumpWidget(
      const WidgetHarness(
        scrollable: true,
        child: RuntimeStatusPanel(
          platformVersion: 'macOS test',
          loadingRuntime: false,
          profile: AqliEdgeProfile(
            formats: {AqliEdgeModelFormat.litert},
            features: {AqliEdgeFeature.text},
          ),
          nativeInfo: null,
          nativeHealth: null,
          delegates: [],
          nativeSmokeError: 'Wait for the native runtime to load',
        ),
      ),
    );

    expect(
      find.text('Blocked: Wait for the native runtime to load'),
      findsOneWidget,
    );
    expect(
      find.text('Resolve the blocked action, then rerun native smoke test'),
      findsOneWidget,
    );
    expect(find.text('blocked'), findsOneWidget);
  });
}

AqliEdgeNativeRuntimeHealth _linkedHealth() {
  return const AqliEdgeNativeRuntimeHealth(
    info: AqliEdgeNativeRuntimeInfo(
      runtime: 'aqli_edge_native',
      version: '0.1.0',
      host: 'darwin-arm64',
      buildProfile: 'snapshot',
      libraryPath: '/tmp/libaqli_edge_runtime.dylib',
      headerPath: '/tmp/aqli_edge_runtime.h',
      formats: {AqliEdgeModelFormat.litert},
      features: {AqliEdgeFeature.text},
      compiled: true,
      litertRuntimeLinked: true,
      litertTextGenerationRunnable: true,
    ),
    delegates: [
      AqliEdgeNativeDelegate(
        name: 'aqli-litert-native',
        kind: 'litert',
        format: 'litert',
        linked: true,
        runnable: true,
        message: 'ready',
      ),
    ],
  );
}
