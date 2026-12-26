package tech.kayys.aqli_edge

import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.PluginRegistry
import android.app.Activity
import android.Manifest
import android.content.pm.PackageManager
import android.content.Context
import android.os.Handler
import android.os.Looper
import java.util.concurrent.Executors
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/** Flutter bridge for the Aqli Edge runtime. */
open class AqliEdgePlugin :
    FlutterPlugin,
    ActivityAware,
    PluginRegistry.RequestPermissionsResultListener,
    MethodCallHandler {
    private data class DelegateRuntimeStatus(
        val linked: Boolean,
        val runnable: Boolean
    )

    private val defaultModelSidecarFiles = listOf(
        "tokenizer.json",
        "tokenizer_config.json",
        "special_tokens_map.json",
        "generation_config.json",
        "config.json"
    )

    // The MethodChannel that will the communication between Flutter and native Android
    //
    // This local reference serves to register the plugin with the Flutter Engine and unregister it
    // when the Flutter Engine is detached from the Activity
    private lateinit var channel: MethodChannel
    private var nativeLoaded = false
    private var nativeLoadError: String? = "native runtime not loaded yet"
    private var appNativeLibraryDirectory: File? = null
    private lateinit var applicationContext: Context
    private var activity: Activity? = null
    private var pendingPermissionResult: Result? = null
    private val audioCapture = AndroidAudioCapture()
    private val audioExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun onAttachedToEngine(flutterPluginBinding: FlutterPlugin.FlutterPluginBinding) {
        applicationContext = flutterPluginBinding.applicationContext
        appNativeLibraryDirectory = File(flutterPluginBinding.applicationContext.applicationInfo.nativeLibraryDir)
        nativeLoaded = loadNativeRuntime()
        channel = MethodChannel(flutterPluginBinding.binaryMessenger, "aqli_edge")
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(
        call: MethodCall,
        result: Result
    ) {
        if (call.method == "audioRequestPermission") {
            if (applicationContext.checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) {
                result.success(true)
            } else if (pendingPermissionResult != null) {
                result.error("AQLI_EDGE_AUDIO_PERMISSION_RESTRICTED", "A microphone permission request is already pending", null)
            } else {
                val host = activity
                if (host == null) {
                    result.error("AQLI_EDGE_AUDIO_PERMISSION_RESTRICTED", "A foreground Android activity is required to request microphone permission", null)
                } else {
                    pendingPermissionResult = result
                    host.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), AUDIO_PERMISSION_REQUEST_CODE)
                }
            }
        } else if (call.method == "audioStartCapture") {
            val arguments = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
            try {
                result.success(audioCapture.start(applicationContext, arguments))
            } catch (error: AudioCaptureException) {
                result.error(error.code, error.message, null)
            } catch (error: SecurityException) {
                result.error("AQLI_EDGE_AUDIO_PERMISSION_DENIED", error.message, null)
            } catch (error: Throwable) {
                result.error("AQLI_EDGE_AUDIO_INITIALIZATION_FAILED", error.message, null)
            }
        } else if (call.method == "audioReadFrame") {
            audioExecutor.execute {
                try {
                    val frame = audioCapture.readFrame()
                    mainHandler.post { result.success(frame) }
                } catch (error: AudioCaptureException) {
                    mainHandler.post { result.error(error.code, error.message, null) }
                } catch (error: Throwable) {
                    mainHandler.post { result.error("AQLI_EDGE_AUDIO_IO_FAILURE", error.message, null) }
                }
            }
        } else if (call.method == "audioStopCapture") {
            // Stop directly: it invalidates the current read generation and
            // releases AudioRecord, allowing an in-flight non-blocking read to exit.
            audioCapture.stop()
            result.success(null)
        } else if (call.method == "getPlatformVersion") {
            result.success("Android ${android.os.Build.VERSION.RELEASE}")
        } else if (call.method == "getRuntimeProfile") {
            result.success(runtimeProfile())
        } else if (call.method == "getNativeRuntimeInfo") {
            result.success(nativeRuntimeInfo())
        } else if (call.method == "getCapabilityManifest") {
            result.success(nativeCapabilityManifest())
        } else if (call.method == "getNativeDelegates") {
            if (!nativeLoaded) {
                result.success("[]")
            } else {
                result.success(nativeRuntimeDelegatesJson())
            }
        } else if (call.method == "probeModel") {
            val arguments = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
            val modelPath = arguments["modelPath"]?.toString() ?: "memory://example-model"
            val format = arguments["format"]?.toString() ?: "litert"
            val mode = arguments["mode"]?.toString() ?: "text"
            probeNativeModel(format, modelPath, mode, result)
        } else if (call.method == "getAdapterDiagnostics") {
            val arguments = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
            val modelPath = arguments["modelPath"]?.toString() ?: "memory://example-model"
            val format = arguments["format"]?.toString() ?: "litert"
            val mode = arguments["mode"]?.toString() ?: "text"
            getNativeAdapterDiagnostics(format, modelPath, mode, result)
        } else if (call.method == "warmModel") {
            val arguments = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
            val modelPath = arguments["modelPath"]?.toString() ?: "memory://example-model"
            val format = arguments["format"]?.toString() ?: "litert"
            val mode = arguments["mode"]?.toString() ?: "text"
            warmNativeModel(format, modelPath, mode, result)
        } else if (call.method == "releaseModelCache") {
            if (nativeLoaded) {
                runCatching { nativeCloseModelCache() }
            }
            result.success(null)
        } else if (call.method == "runOperation" || call.method == "runText") {
            val arguments = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
            val prompt = arguments["prompt"]?.toString() ?: ""
            val modelPath = arguments["modelPath"]?.toString() ?: "memory://example-model"
            val format = arguments["format"]?.toString() ?: "litert"
            val mode = arguments["mode"]?.toString() ?: "text"
            val voice = arguments["voice"]?.toString()
            val outputPath = arguments["outputPath"]?.toString()
            val maxGeneratedTokens = arguments["maxGeneratedTokens"]
                ?.toString()
                ?.toIntOrNull() ?: 0
            runNativeOperation(
                format,
                modelPath,
                prompt,
                mode,
                voice,
                outputPath,
                maxGeneratedTokens,
                result
            )
        } else {
            result.notImplemented()
        }
    }

    private fun getNativeAdapterDiagnostics(
        format: String,
        modelPath: String,
        mode: String,
        result: Result
    ) {
        if (!nativeLoaded) {
            result.error(
                "AQLI_EDGE_NATIVE_UNAVAILABLE",
                "aqli_edge Android native runtime is not loaded",
                mapOf("format" to format, "modelPath" to modelPath, "mode" to mode)
            )
            return
        }
        val text = runCatching { nativeAdapterDiagnostics(format, modelPath, mode) }
            .getOrElse {
                result.error(
                    "AQLI_EDGE_NATIVE_EXCEPTION",
                    it.message ?: "aqli_edge Android native diagnostics failed",
                    mapOf("format" to format, "modelPath" to modelPath, "mode" to mode)
                )
                return
            }
        val status = runCatching { nativeLastStatus() }.getOrDefault(0)
        if (status == 0) {
            result.success(text)
        } else {
            result.error(
                statusCode(status),
                text,
                mapOf("format" to format, "modelPath" to modelPath, "mode" to mode)
            )
        }
    }

    private fun probeNativeModel(
        format: String,
        modelPath: String,
        mode: String,
        result: Result
    ) {
        if (!nativeLoaded) {
            result.error(
                "AQLI_EDGE_NATIVE_UNAVAILABLE",
                "aqli_edge Android native runtime is not loaded",
                mapOf("format" to format, "modelPath" to modelPath, "mode" to mode)
            )
            return
        }
        val text = runCatching { nativeProbeModel(format, modelPath, mode) }
            .getOrElse {
                result.error(
                    "AQLI_EDGE_NATIVE_EXCEPTION",
                    it.message ?: "aqli_edge Android native probe failed",
                    mapOf("format" to format, "modelPath" to modelPath, "mode" to mode)
                )
                return
            }
        val status = runCatching { nativeLastStatus() }.getOrDefault(0)
        if (status == 0) {
            result.success(text)
        } else {
            result.error(
                statusCode(status),
                text,
                mapOf("format" to format, "modelPath" to modelPath, "mode" to mode)
            )
        }
    }


    /**
     * Reports capabilities backed by the currently loaded native runtime.
     * Library linkage does not prove operation verification or offline behavior.
     */
    private fun nativeCapabilityManifest(): Map<String, Any?> {
        val delegates = nativeDelegateStatuses()
        fun isBackendPackaged(id: String): Boolean {
            val libraryName = when (id) {
                "litert" -> "libLiteRt.so"
                "onnx-runtime" -> "libonnxruntime.so"
                else -> return false
            }
            val directory = appNativeLibraryDirectory ?: return false
            return File(directory, libraryName).isFile
        }

        fun backend(id: String, status: DelegateRuntimeStatus?): Map<String, Any?> {
            val linked = nativeLoaded && (status?.linked ?: false)
            val packaged = isBackendPackaged(id)
            return mapOf(
                "id" to id,
                "linked" to linked,
                "packaged" to packaged,
                "verified" to false,
                "version" to null,
                "accelerators" to emptyList<String>()
            )
        }

        val litert = delegates["litert"]
        val onnx = delegates["onnx"]
        val litertPackaged = isBackendPackaged("litert")
        val onnxPackaged = isBackendPackaged("onnx-runtime")
        val selected = when {
            nativeLoaded && litert?.linked == true && litertPackaged && litert.runnable -> "litert" to litert
            nativeLoaded && onnx?.linked == true && onnxPackaged && onnx.runnable -> "onnx-runtime" to onnx
            litert != null -> "litert" to litert
            onnx != null -> "onnx-runtime" to onnx
            else -> "litert" to null
        }
        val status = selected.second
        val linked = nativeLoaded && (status?.linked ?: false)
        val packaged = isBackendPackaged(selected.first)
        val available = linked && packaged
        val runnable = available && (status?.runnable ?: false)
        val operation = mapOf(
            "id" to "text-generation",
            "declared" to nativeLoaded,
            "available" to available,
            "compatible" to runnable,
            "runnable" to runnable,
            "verified" to false,
            "offline" to false,
            "streaming" to false,
            "backend" to selected.first,
            "modelIds" to emptyList<String>(),
            "reason" to if (runnable) {
                "Native delegate reports runnable; model-specific readiness is checked per request"
            } else if (!nativeLoaded) {
                nativeLoadError ?: "Native runtime is not loaded"
            } else {
                if (!linked) "No linked LiteRT or ONNX text-generation delegate is reported" else if (!packaged) "Backend delegate is linked but its runtime library is not present in the installed app native-library directory" else "Backend is packaged but its delegate is not runnable"
            }
        )
        val version = if (nativeLoaded) {
            runCatching { nativeRuntimeVersion() }.getOrDefault("0.0.0")
        } else "0.0.0"
        return mapOf(
            "schemaVersion" to 1,
            "runtime" to mapOf("name" to "aqli_edge", "version" to version, "origin" to "android-native-runtime"),
            "target" to mapOf("platform" to "android", "abis" to android.os.Build.SUPPORTED_ABIS.toList()),
            "formats" to listOf(
                mapOf("id" to "litert", "policy" to "execution-priority", "extensions" to listOf(".litertlm", ".litert", ".tflite", ".task")),
                mapOf("id" to "onnx", "policy" to "execution-priority", "extensions" to listOf(".onnx")),
                mapOf("id" to "safetensors", "policy" to "import-only", "extensions" to listOf(".safetensors")),
                mapOf("id" to "gguf", "policy" to "deferred", "extensions" to listOf(".gguf"))
            ),
            "backends" to listOf(backend("litert", litert), backend("litert-lm", null), backend("onnx-runtime", onnx)),
            "operations" to listOf(operation),
            "artifacts" to emptyList<Map<String, Any?>>()
        )
    }

    private fun runtimeProfile(): Map<String, Any>? {
        if (!nativeLoaded) {
            return null
        }
        return runCatching { profileFromJson(nativeRuntimeProfileJson()) }
            .getOrElse { fallbackProfile() }
    }

    private fun fallbackProfile(): Map<String, Any> {
        return mapOf(
            "runtimeTarget" to "mobile",
            "pluginPath" to "mobile/aqli_edge",
            "modelFormats" to listOf("litert", "onnx"),
            "mobileFeatures" to listOf(
                "image-segmentation",
                "ml",
                "multimodal",
                "nlp",
                "speech-to-text",
                "text",
                "tts",
                "video-segmentation",
                "vision",
                "whisper"
            ),
            "modelSidecarFiles" to defaultModelSidecarFiles
        )
    }

    private fun nativeRuntimeInfo(): Map<String, Any> {
        val profile = runtimeProfile() ?: fallbackProfile()
        val version = if (nativeLoaded) {
            runCatching { nativeRuntimeVersion() }.getOrDefault("0.1.0")
        } else {
            "0.1.0"
        }
        val delegates = nativeDelegateStatuses()
        val litert = delegates["litert"]
        val onnx = delegates["onnx"]
        val buildProfile = if (nativeLoaded) {
            runCatching { nativeRuntimeBuildProfile() }.getOrDefault("snapshot")
        } else {
            "snapshot"
        }
        return profile + mapOf(
            "runtime" to "aqli_edge_native",
            "version" to version,
            "runtimeOrigin" to "aqli-builder-native-c",
            "runtimeIntegration" to "flutter-method-channel-ffi-native-c",
            "aqliRelationship" to "generated-by-aqli-builder",
            "usesAqliCli" to false,
            "usesAqliJvmRuntime" to false,
            "host" to "android",
            "buildProfile" to buildProfile,
            "nativeLibraryName" to ANDROID_NATIVE_LIBRARY_FILE_NAME,
            "runtimeLoadError" to (nativeLoadError ?: ""),
            "libraryPath" to "libaqli_edge_runtime.so",
            "headerPath" to "native/include/aqli_edge_runtime.h",
            "compiled" to nativeLoaded,
            "runtimeExportsVerified" to nativeLoaded,
            "runtimeExportSymbolCount" to if (nativeLoaded) REQUIRED_NATIVE_EXPORT_SYMBOL_COUNT else 0,
            "litertRuntimeLinked" to (litert?.linked ?: false),
            "litertTextGenerationRunnable" to (litert?.runnable ?: false),
            "onnxRuntimeLinked" to (onnx?.linked ?: false),
            "onnxTextGenerationRunnable" to (onnx?.runnable ?: false),
            "androidLiteRtRuntimePackaged" to (litert?.linked ?: false),
            "androidOnnxRuntimePackaged" to (onnx?.linked ?: false),
            "invalidNativeLibraries" to emptyList<Map<String, String>>()
        )
    }

    private fun nativeDelegateStatuses(): Map<String, DelegateRuntimeStatus> {
        if (!nativeLoaded) {
            return emptyMap()
        }
        return runCatching {
            val statuses = mutableMapOf<String, DelegateRuntimeStatus>()
            val delegates = JSONArray(nativeRuntimeDelegatesJson())
            for (index in 0 until delegates.length()) {
                val delegate = delegates.optJSONObject(index) ?: continue
                val kind = delegate.optString("kind")
                val format = delegate.optString("format")
                val status = DelegateRuntimeStatus(
                    linked = delegate.optBoolean("linked", false),
                    runnable = delegate.optBoolean("runnable", false)
                )
                if (kind == "litert" || format == "litert") {
                    statuses["litert"] = status
                } else if (kind == "onnx" || format == "onnx") {
                    statuses["onnx"] = status
                }
            }
            statuses.toMap()
        }.getOrDefault(emptyMap())
    }

    private fun profileFromJson(raw: String): Map<String, Any> {
        val json = JSONObject(raw)
        return mapOf(
            "runtimeTarget" to json.optString("runtimeTarget", "mobile"),
            "pluginPath" to json.optString("pluginPath", "mobile/aqli_edge"),
            "modelFormats" to jsonStringList(json, "modelFormats"),
            "mobileFeatures" to jsonStringList(json, "mobileFeatures"),
            "modelSidecarFiles" to jsonStringList(json, "modelSidecarFiles")
                .ifEmpty { defaultModelSidecarFiles }
        )
    }

    private fun jsonStringList(
        json: JSONObject,
        key: String
    ): List<String> {
        val array = json.optJSONArray(key) ?: return emptyList()
        return (0 until array.length())
            .mapNotNull { index -> array.optString(index).takeIf { it.isNotBlank() } }
    }

    private fun runNativeOperation(
        format: String,
        modelPath: String,
        prompt: String,
        mode: String,
        voice: String?,
        outputPath: String?,
        maxGeneratedTokens: Int,
        result: Result
    ) {
        if (!nativeLoaded) {
            result.error(
                "AQLI_EDGE_NATIVE_UNAVAILABLE",
                "aqli_edge Android native runtime is not loaded",
                mapOf("format" to format, "modelPath" to modelPath, "mode" to mode)
            )
            return
        }
        if (nativeDelegateStatuses()[format]?.runnable != true) {
            result.error(
                "AQLI_EDGE_OPERATION_NOT_RUNNABLE",
                "No runnable native delegate is available for format $format",
                mapOf("format" to format, "modelPath" to modelPath, "mode" to mode)
            )
            return
        }
        val text = runCatching {
            nativeRunOperation(
                format,
                modelPath,
                prompt,
                mode,
                voice,
                outputPath,
                maxGeneratedTokens
            )
        }
            .getOrElse {
                result.error(
                    "AQLI_EDGE_NATIVE_EXCEPTION",
                    it.message ?: "aqli_edge Android native call failed",
                    mapOf("format" to format, "modelPath" to modelPath, "mode" to mode)
                )
                return
            }
        val status = runCatching { nativeLastStatus() }.getOrDefault(0)
        if (status == 0) {
            result.success(text)
        } else {
            result.error(
                statusCode(status),
                text,
                mapOf("format" to format, "modelPath" to modelPath, "mode" to mode)
            )
        }
    }

    private fun warmNativeModel(
        format: String,
        modelPath: String,
        mode: String,
        result: Result
    ) {
        if (!nativeLoaded) {
            result.error(
                "AQLI_EDGE_NATIVE_UNAVAILABLE",
                "aqli_edge Android native runtime is not loaded",
                mapOf("format" to format, "modelPath" to modelPath, "mode" to mode)
            )
            return
        }
        runCatching { nativeWarmModel(format, modelPath, mode) }
            .getOrElse {
                result.error(
                    "AQLI_EDGE_NATIVE_EXCEPTION",
                    it.message ?: "aqli_edge Android native warm failed",
                    mapOf("format" to format, "modelPath" to modelPath, "mode" to mode)
                )
                return
            }
        val status = runCatching { nativeLastStatus() }.getOrDefault(0)
        if (status == 0) {
            result.success(null)
        } else {
            result.error(
                statusCode(status),
                runCatching { nativeLastError() }
                    .getOrDefault("aqli_edge Android native warm failed"),
                mapOf("format" to format, "modelPath" to modelPath, "mode" to mode)
            )
        }
    }

    private fun statusCode(status: Int): String {
        return when (status) {
            1 -> "AQLI_EDGE_INVALID_ARGUMENT"
            2 -> "AQLI_EDGE_UNSUPPORTED_FORMAT"
            4 -> "AQLI_EDGE_BACKEND_NOT_LINKED"
            5 -> "AQLI_EDGE_UNSUPPORTED_FEATURE"
            6 -> "AQLI_EDGE_DELEGATE_NOT_READY"
            else -> "AQLI_EDGE_ERROR_$status"
        }
    }

    private fun loadNativeRuntime(): Boolean {
        return try {
            System.loadLibrary(NATIVE_LIBRARY_NAME)
            nativeLoadError = null
            true
        } catch (error: UnsatisfiedLinkError) {
            nativeLoadError = error.message ?: "failed to load $ANDROID_NATIVE_LIBRARY_FILE_NAME"
            false
        } catch (error: SecurityException) {
            nativeLoadError = error.message ?: "permission denied loading $ANDROID_NATIVE_LIBRARY_FILE_NAME"
            false
        }
    }

    private external fun nativeRuntimeVersion(): String

    private external fun nativeRuntimeProfileJson(): String

    private external fun nativeRuntimeDelegatesJson(): String

    private external fun nativeRuntimeBuildProfile(): String

    private external fun nativeLastStatus(): Int

    private external fun nativeLastError(): String

    private external fun nativeCloseModelCache()

    private external fun nativeWarmModel(
        format: String,
        modelPath: String,
        mode: String
    )

    private external fun nativeProbeModel(
        format: String,
        modelPath: String,
        mode: String
    ): String

    private external fun nativeAdapterDiagnostics(
        format: String,
        modelPath: String,
        mode: String
    ): String

    private external fun nativeRunOperation(
        format: String,
        modelPath: String,
        prompt: String,
        mode: String,
        voice: String?,
        outputPath: String?,
        maxGeneratedTokens: Int
    ): String

    private external fun nativeRunText(
        format: String,
        modelPath: String,
        prompt: String,
        mode: String,
        voice: String?,
        outputPath: String?,
        maxGeneratedTokens: Int
    ): String

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
        binding.addRequestPermissionsResultListener(this)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activity = null
        pendingPermissionResult?.error(
            "AQLI_EDGE_AUDIO_PERMISSION_RESTRICTED",
            "Activity was recreated before microphone permission completed",
            null
        )
        pendingPermissionResult = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        activity = binding.activity
        binding.addRequestPermissionsResultListener(this)
    }

    override fun onDetachedFromActivity() {
        activity = null
        pendingPermissionResult?.error(
            "AQLI_EDGE_AUDIO_PERMISSION_RESTRICTED",
            "Host activity detached before microphone permission completed",
            null
        )
        pendingPermissionResult = null
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ): Boolean {
        if (requestCode != AUDIO_PERMISSION_REQUEST_CODE) return false
        val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
        pendingPermissionResult?.success(granted)
        pendingPermissionResult = null
        return true
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        if (nativeLoaded) {
            runCatching { nativeCloseModelCache() }
        }
        channel.setMethodCallHandler(null)
        audioCapture.stop()
        audioExecutor.shutdown()
    }

    private companion object {
        const val AUDIO_PERMISSION_REQUEST_CODE = 0xA041
        const val NATIVE_LIBRARY_NAME = "aqli_edge_runtime"
        const val ANDROID_NATIVE_LIBRARY_FILE_NAME = "libaqli_edge_runtime.so"
        const val REQUIRED_NATIVE_EXPORT_SYMBOL_COUNT = 30
    }
}
