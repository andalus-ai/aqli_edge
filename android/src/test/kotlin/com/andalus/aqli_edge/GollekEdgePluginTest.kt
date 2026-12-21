package com.andalus.aqli_edge

import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.mockito.ArgumentCaptor
import org.mockito.Mockito
import tech.kayys.aqli_edge.AqliEdgePlugin
import kotlin.test.assertEquals
import kotlin.test.Test

/*
 * This demonstrates a simple unit test of the Kotlin portion of this plugin's implementation.
 *
 * Once you have built the plugin's example app, you can run these tests from the command
 * line by running `./gradlew testDebugUnitTest` in the `example/android/` directory, or
 * you can run them directly from IDEs that support JUnit such as Android Studio.
 */

internal class AqliEdgePluginTest {
    @Test
    fun onMethodCall_getPlatformVersion_returnsExpectedValue() {
        val plugin = AqliEdgePlugin()

        val call = MethodCall("getPlatformVersion", null)
        val mockResult: MethodChannel.Result = Mockito.mock(MethodChannel.Result::class.java)
        plugin.onMethodCall(call, mockResult)

        Mockito.verify(mockResult).success("Android " + android.os.Build.VERSION.RELEASE)
    }

    @Test
    fun onMethodCall_getNativeRuntimeInfo_reportsUnavailableNativeDiagnostics() {
        val plugin = AqliEdgePlugin()

        val call = MethodCall("getNativeRuntimeInfo", null)
        val mockResult: MethodChannel.Result = Mockito.mock(MethodChannel.Result::class.java)
        plugin.onMethodCall(call, mockResult)

        val captor = ArgumentCaptor.forClass(Any::class.java)
        Mockito.verify(mockResult).success(captor.capture())
        @Suppress("UNCHECKED_CAST")
        val info = captor.value as Map<String, Any>

        assertEquals("aqli_edge_native", info["runtime"])
        assertEquals("aqli-builder-native-c", info["runtimeOrigin"])
        assertEquals("flutter-method-channel-ffi-native-c", info["runtimeIntegration"])
        assertEquals("generated-by-aqli-builder", info["aqliRelationship"])
        assertEquals(false, info["usesAqliCli"])
        assertEquals(false, info["usesAqliJvmRuntime"])
        assertEquals("android", info["host"])
        assertEquals("libaqli_edge_runtime.so", info["nativeLibraryName"])
        assertEquals("native runtime not loaded yet", info["runtimeLoadError"])
        assertEquals(false, info["compiled"])
        assertEquals(false, info["runtimeExportsVerified"])
        assertEquals(0, info["runtimeExportSymbolCount"])
        assertEquals(false, info["litertRuntimeLinked"])
        assertEquals(false, info["litertTextGenerationRunnable"])
        assertEquals(false, info["onnxRuntimeLinked"])
        assertEquals(false, info["onnxTextGenerationRunnable"])
        assertEquals(false, info["androidLiteRtRuntimePackaged"])
        assertEquals(false, info["androidOnnxRuntimePackaged"])
        assertEquals(listOf("litert", "onnx"), info["modelFormats"])
    }
}
