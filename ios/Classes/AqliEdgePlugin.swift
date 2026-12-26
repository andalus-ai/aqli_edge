import Flutter
import UIKit
#if SWIFT_PACKAGE
import aqli_edge_runtime
#endif

/// Bridges Flutter method calls to the generated Aqli Edge native runtime.
public class AqliEdgePlugin: NSObject, FlutterPlugin {
  private static let requiredRuntimeExportSymbolCount = 18
  private static let defaultModelSidecarFiles = [
    "tokenizer.json",
    "tokenizer_config.json",
    "special_tokens_map.json",
    "generation_config.json",
    "config.json"
  ]
  private let nativeModelQueue = DispatchQueue(label: "tech.kayys.aqli_edge.native-model")
  private var cachedModelKey: String?
  private var cachedModelHandle: UInt64 = 0

  public override init() {
    super.init()
    Self.configureEmbeddedLiteRtFramework()
  }

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "aqli_edge", binaryMessenger: registrar.messenger())
    let instance = AqliEdgePlugin()
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  deinit {
    closeCachedNativeModel()
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "getPlatformVersion":
      result("iOS " + UIDevice.current.systemVersion)
    case "getRuntimeProfile":
      result(Self.runtimeProfile)
    case "getNativeRuntimeInfo":
      result(Self.nativeRuntimeInfo(host: "ios"))
    case "getCapabilityManifest":
      result(Self.capabilityManifest())
    case "getNativeDelegates":
      result(Self.cString(aqli_edge_runtime_delegates_json()))
    case "probeModel":
      let arguments = call.arguments as? [String: Any]
      let modelPath = arguments?["modelPath"] as? String ?? "memory://example-model"
      let format = arguments?["format"] as? String ?? "litert"
      let mode = arguments?["mode"] as? String ?? "text"
      let nativeResult = Self.runNativeProbe(
        format: format,
        modelPath: modelPath,
        mode: mode
      )
      if nativeResult.status == AQLI_EDGE_OK {
        result(nativeResult.text)
      } else {
        result(FlutterError(
          code: Self.statusCode(nativeResult.status),
          message: nativeResult.text,
          details: [
            "format": format,
            "modelPath": modelPath,
            "mode": mode
          ]
        ))
      }
    case "getAdapterDiagnostics":
      let arguments = call.arguments as? [String: Any]
      let modelPath = arguments?["modelPath"] as? String ?? "memory://example-model"
      let format = arguments?["format"] as? String ?? "litert"
      let mode = arguments?["mode"] as? String ?? "text"
      let nativeResult = Self.runNativeAdapterDiagnostics(
        format: format,
        modelPath: modelPath,
        mode: mode
      )
      if nativeResult.status == AQLI_EDGE_OK {
        result(nativeResult.text)
      } else {
        result(FlutterError(
          code: Self.statusCode(nativeResult.status),
          message: nativeResult.text,
          details: [
            "format": format,
            "modelPath": modelPath,
            "mode": mode
          ]
        ))
      }
    case "warmModel":
      let arguments = call.arguments as? [String: Any]
      let modelPath = arguments?["modelPath"] as? String ?? "memory://example-model"
      let format = arguments?["format"] as? String ?? "litert"
      let mode = arguments?["mode"] as? String ?? "text"
      let warmStatus = warmCachedNativeModel(
        format: format,
        modelPath: modelPath,
        mode: mode
      )
      if warmStatus == AQLI_EDGE_OK {
        result(nil)
      } else {
        result(FlutterError(
          code: Self.statusCode(warmStatus),
          message: Self.cString(aqli_edge_runtime_last_error()),
          details: [
            "format": format,
            "modelPath": modelPath,
            "mode": mode
          ]
        ))
      }
    case "releaseModelCache":
      closeCachedNativeModel()
      result(nil)
    case "runOperation", "runText":
      let arguments = call.arguments as? [String: Any]
      let prompt = arguments?["prompt"] as? String ?? ""
      let modelPath = arguments?["modelPath"] as? String ?? "memory://example-model"
      let format = arguments?["format"] as? String ?? "litert"
      let mode = arguments?["mode"] as? String ?? "text"
      let voice = arguments?["voice"] as? String
      let outputPath = arguments?["outputPath"] as? String
      let maxGeneratedTokens = arguments?["maxGeneratedTokens"] as? Int ?? 0
      let nativeResult = runNativeOperation(
        format: format,
        modelPath: modelPath,
        prompt: prompt,
        mode: mode,
        voice: voice,
        outputPath: outputPath,
        maxGeneratedTokens: maxGeneratedTokens
      )
      if nativeResult.status == AQLI_EDGE_OK {
        result(nativeResult.text)
      } else {
        result(FlutterError(
          code: Self.statusCode(nativeResult.status),
          message: nativeResult.text,
          details: [
            "format": format,
            "modelPath": modelPath,
            "mode": mode
          ]
        ))
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// Build the shared v1 manifest from the delegates actually reported by
  /// the linked C runtime. Linkage is not treated as model verification or
  /// proof of airplane-mode execution.
  private static func capabilityManifest() -> [String: Any] {
    let delegates = nativeDelegateStatuses()
    let litert = delegates["litert"]
    let onnx = delegates["onnx"]
    let litertPackaged = hasEmbeddedLiteRtFramework()
    // ONNX Runtime is not currently embedded by the iOS plugin target.
    let onnxPackaged = false
    let selected: (id: String, status: (linked: Bool, runnable: Bool)?, packaged: Bool) = {
      if litert?.linked == true && litertPackaged && litert?.runnable == true {
        return ("litert", litert, litertPackaged)
      }
      if onnx?.linked == true && onnxPackaged && onnx?.runnable == true {
        return ("onnx-runtime", onnx, onnxPackaged)
      }
      if litert != nil { return ("litert", litert, litertPackaged) }
      if onnx != nil { return ("onnx-runtime", onnx, onnxPackaged) }
      return ("litert", nil, litertPackaged)
    }()
    let linked = selected.status?.linked ?? false
    let packaged = selected.packaged
    let available = linked && packaged
    let runnable = available && (selected.status?.runnable ?? false)
    let minimumOsVersion = "13.0"

    func backend(
      _ identifier: String,
      _ status: (linked: Bool, runnable: Bool)?,
      _ isPackaged: Bool
    ) -> [String: Any] {
      return [
        "id": identifier,
        "linked": status?.linked ?? false,
        "packaged": isPackaged,
        "verified": false,
        "version": NSNull(),
        "accelerators": [String]()
      ]
    }

    let operationReason: String
    if runnable {
      operationReason = "Native delegate reports runnable; model-specific readiness is checked per request"
    } else if !linked {
      operationReason = "No linked LiteRT or ONNX text-generation delegate is reported"
    } else if !packaged {
      operationReason = "Backend delegate is linked but its runtime framework is not embedded in the app bundle"
    } else {
      operationReason = "Backend is packaged but its delegate is not runnable"
    }

    let operation: [String: Any] = [
      "id": "text-generation",
      "declared": true,
      "available": available,
      "compatible": runnable,
      "runnable": runnable,
      "verified": false,
      "offline": false,
      "streaming": false,
      "backend": selected.id,
      "modelIds": [String](),
      "reason": operationReason
    ]

    return [
      "schemaVersion": 1,
      "runtime": [
        "name": "aqli_edge",
        "version": cString(aqli_edge_runtime_version()),
        "origin": "ios-native-runtime"
      ],
      "target": [
        "platform": "ios",
        "abis": [Self.nativeArchitecture],
        "minimumOsVersion": minimumOsVersion
      ],
      "formats": [
        ["id": "litert", "policy": "execution-priority", "extensions": [".litertlm", ".litert", ".tflite", ".task"]],
        ["id": "onnx", "policy": "execution-priority", "extensions": [".onnx"]],
        ["id": "safetensors", "policy": "import-only", "extensions": [".safetensors"]],
        ["id": "gguf", "policy": "deferred", "extensions": [".gguf"]]
      ],
      "backends": [
        backend("litert", litert, litertPackaged),
        backend("litert-lm", nil, false),
        backend("onnx-runtime", onnx, onnxPackaged)
      ],
      "operations": [operation],
      "artifacts": [[String: Any]]()
    ]
  }

  /// Returns true only when an embedded LiteRT framework executable exists
  /// inside the installed app bundle. Successful delegate linkage alone is
  /// not sufficient evidence that the backend ships with the application.
  private static func hasEmbeddedLiteRtFramework() -> Bool {
    let frameworksURL = Bundle.main.privateFrameworksURL
      ?? Bundle.main.bundleURL.appendingPathComponent("Frameworks", isDirectory: true)
    guard let frameworkURLs = try? FileManager.default.contentsOfDirectory(
      at: frameworksURL,
      includingPropertiesForKeys: [.isDirectoryKey],
      options: [.skipsHiddenFiles]
    ) else {
      return false
    }

    return frameworkURLs.contains { frameworkURL in
      guard frameworkURL.pathExtension == "framework",
        let frameworkBundle = Bundle(url: frameworkURL),
        let executable = frameworkBundle.infoDictionary?["CFBundleExecutable"] as? String
      else {
        return false
      }
      let identity = "\(frameworkURL.lastPathComponent) \(executable)".lowercased()
      guard identity.contains("litert") || identity.contains("lite_rt") else {
        return false
      }
      let executableURL = frameworkURL.appendingPathComponent(executable)
      return FileManager.default.isReadableFile(atPath: executableURL.path)
    }
  }

  /// Configure the C loader with the executable inside an embedded LiteRT
  /// framework. Bundle metadata is used instead of guessing a dylib filename.
  /// The C runtime performs dlopen and validates required LiteRT symbols when
  /// a model is first opened.
  private static func configureEmbeddedLiteRtFramework() {
    let frameworksURL = Bundle.main.privateFrameworksURL
      ?? Bundle.main.bundleURL.appendingPathComponent("Frameworks", isDirectory: true)
    guard let frameworkURLs = try? FileManager.default.contentsOfDirectory(
      at: frameworksURL,
      includingPropertiesForKeys: [.isDirectoryKey],
      options: [.skipsHiddenFiles]
    ) else {
      return
    }

    for frameworkURL in frameworkURLs where frameworkURL.pathExtension == "framework" {
      guard let frameworkBundle = Bundle(url: frameworkURL),
        let executable = frameworkBundle.infoDictionary?["CFBundleExecutable"] as? String
      else {
        continue
      }
      let identity = "\(frameworkURL.lastPathComponent) \(executable)".lowercased()
      guard identity.contains("litert") || identity.contains("lite_rt") else {
        continue
      }
      let executableURL = frameworkURL.appendingPathComponent(executable)
      guard FileManager.default.isReadableFile(atPath: executableURL.path) else {
        continue
      }
      let status = executableURL.path.withCString {
        aqli_edge_runtime_set_litert_library_path($0)
      }
      if status == AQLI_EDGE_OK {
        return
      }
    }
  }

  private static var nativeArchitecture: String {
    #if arch(arm64)
    return "arm64"
    #elseif arch(x86_64)
    return "x86_64"
    #else
    return "unknown"
    #endif
  }

  private static var runtimeProfile: [String: Any] {
    if let profile = profileFromJson(cString(aqli_edge_runtime_profile_json())) {
      return profile
    }
    return [
      "runtimeTarget": "mobile",
      "pluginPath": "mobile/aqli_edge",
      "modelFormats": csvList(cString(aqli_edge_runtime_model_formats_csv())),
      "mobileFeatures": csvList(cString(aqli_edge_runtime_mobile_features_csv())),
      "modelSidecarFiles": defaultModelSidecarFiles
    ]
  }

  private static func nativeRuntimeInfo(host: String) -> [String: Any] {
    var info = runtimeProfile
    let delegates = nativeDelegateStatuses()
    let litert = delegates["litert"]
    let onnx = delegates["onnx"]
    info["runtime"] = "aqli_edge_native"
    info["version"] = cString(aqli_edge_runtime_version())
    info["runtimeOrigin"] = "aqli-builder-native-c"
    info["runtimeIntegration"] = "flutter-method-channel-ffi-native-c"
    info["aqliRelationship"] = "generated-by-aqli-builder"
    info["usesAqliCli"] = false
    info["usesAqliJvmRuntime"] = false
    info["host"] = host
    info["buildProfile"] = cString(aqli_edge_runtime_build_profile())
    info["libraryPath"] = "linked-by-cocoapods"
    info["headerPath"] = "native/include/aqli_edge_runtime.h"
    info["compiled"] = true
    info["runtimeExportsVerified"] = true
    info["runtimeExportSymbolCount"] = requiredRuntimeExportSymbolCount
    info["litertRuntimeLinked"] = litert?.linked ?? false
    info["litertTextGenerationRunnable"] = litert?.runnable ?? false
    info["onnxRuntimeLinked"] = onnx?.linked ?? false
    info["onnxTextGenerationRunnable"] = onnx?.runnable ?? false
    return info
  }

  private func cachedNativeModelHandleUnlocked(
    format: String,
    modelPath: String
  ) -> (status: Int, handle: UInt64) {
    let key = "\(format)\n\(modelPath)"
    if cachedModelHandle != 0 && cachedModelKey == key {
      return (AQLI_EDGE_OK, cachedModelHandle)
    }

    closeCachedNativeModelUnlocked()
    var handle: UInt64 = 0
    let status = format.withCString { formatPointer in
      modelPath.withCString { modelPathPointer in
        aqli_edge_runtime_open_model(formatPointer, modelPathPointer, &handle)
      }
    }
    if status == AQLI_EDGE_OK {
      cachedModelKey = key
      cachedModelHandle = handle
    }
    return (Int(status), handle)
  }

  private func closeCachedNativeModel() {
    nativeModelQueue.sync {
      closeCachedNativeModelUnlocked()
    }
  }

  private func closeCachedNativeModelUnlocked() {
    if cachedModelHandle != 0 {
      _ = aqli_edge_runtime_close_model(cachedModelHandle)
      cachedModelHandle = 0
      cachedModelKey = nil
    }
  }

  private func warmCachedNativeModel(
    format: String,
    modelPath: String,
    mode: String
  ) -> Int {
    guard let delegate = Self.nativeDelegateStatuses()[format],
      delegate.linked && delegate.runnable
    else {
      return AQLI_EDGE_ERROR_DELEGATE_NOT_READY
    }
    return nativeModelQueue.sync {
      let cachedHandle = cachedNativeModelHandleUnlocked(format: format, modelPath: modelPath)
      if cachedHandle.status != AQLI_EDGE_OK {
        return cachedHandle.status
      }
      let status = mode.withCString { modePointer in
        aqli_edge_runtime_warm_model(cachedHandle.handle, modePointer)
      }
      return Int(status)
    }
  }

  private func runNativeOperation(
    format: String,
    modelPath: String,
    prompt: String,
    mode: String,
    voice: String?,
    outputPath: String?,
    maxGeneratedTokens: Int
  ) -> (status: Int, text: String) {
    guard let delegate = Self.nativeDelegateStatuses()[format],
      delegate.linked && delegate.runnable
    else {
      return (
        AQLI_EDGE_ERROR_DELEGATE_NOT_READY,
        "No runnable native delegate is available for format \(format)"
      )
    }
    return nativeModelQueue.sync {
      let cachedHandle = cachedNativeModelHandleUnlocked(format: format, modelPath: modelPath)
      if cachedHandle.status != AQLI_EDGE_OK {
        return (cachedHandle.status, Self.cString(aqli_edge_runtime_last_error()))
      }
      let handle = cachedHandle.handle

      var outputLength = 0
      var status = prompt.withCString { promptPointer in
        mode.withCString { modePointer in
          Self.withOptionalCString(voice) { voicePointer in
            Self.withOptionalCString(outputPath) { outputPathPointer in
              aqli_edge_runtime_run_operation(
                handle,
                promptPointer,
                modePointer,
                voicePointer,
                outputPathPointer,
                CInt(maxGeneratedTokens),
                nil,
                &outputLength
              )
            }
          }
        }
      }
      if status != AQLI_EDGE_ERROR_BUFFER_TOO_SMALL || outputLength <= 0 {
        return (Int(status), Self.cString(aqli_edge_runtime_last_error()))
      }

      var output = [CChar](repeating: 0, count: outputLength)
      status = output.withUnsafeMutableBufferPointer { outputPointer in
        prompt.withCString { promptPointer in
          mode.withCString { modePointer in
            Self.withOptionalCString(voice) { voicePointer in
              Self.withOptionalCString(outputPath) { outputPathPointer in
                aqli_edge_runtime_run_operation(
                  handle,
                  promptPointer,
                  modePointer,
                  voicePointer,
                  outputPathPointer,
                  CInt(maxGeneratedTokens),
                  outputPointer.baseAddress,
                  &outputLength
                )
              }
            }
          }
        }
      }
      if status != AQLI_EDGE_OK {
        return (Int(status), Self.cString(aqli_edge_runtime_last_error()))
      }
      return (AQLI_EDGE_OK, String(cString: output))
    }
  }

  private static func runNativeProbe(
    format: String,
    modelPath: String,
    mode: String
  ) -> (status: Int, text: String) {
    var outputLength = 0
    var status = format.withCString { formatPointer in
      modelPath.withCString { modelPathPointer in
        mode.withCString { modePointer in
          aqli_edge_runtime_probe_model(
            formatPointer,
            modelPathPointer,
            modePointer,
            nil,
            &outputLength
          )
        }
      }
    }
    if status != AQLI_EDGE_ERROR_BUFFER_TOO_SMALL || outputLength <= 0 {
      return (Int(status), cString(aqli_edge_runtime_last_error()))
    }

    var output = [CChar](repeating: 0, count: outputLength)
    status = output.withUnsafeMutableBufferPointer { outputPointer in
      format.withCString { formatPointer in
        modelPath.withCString { modelPathPointer in
          mode.withCString { modePointer in
            aqli_edge_runtime_probe_model(
              formatPointer,
              modelPathPointer,
              modePointer,
              outputPointer.baseAddress,
              &outputLength
            )
          }
        }
      }
    }
    if status != AQLI_EDGE_OK {
      return (Int(status), cString(aqli_edge_runtime_last_error()))
    }
    return (AQLI_EDGE_OK, String(cString: output))
  }

  private static func runNativeAdapterDiagnostics(
    format: String,
    modelPath: String,
    mode: String
  ) -> (status: Int, text: String) {
    var outputLength = 0
    var status = format.withCString { formatPointer in
      modelPath.withCString { modelPathPointer in
        mode.withCString { modePointer in
          aqli_edge_runtime_adapter_diagnostics(
            formatPointer,
            modelPathPointer,
            modePointer,
            nil,
            &outputLength
          )
        }
      }
    }
    if status != AQLI_EDGE_ERROR_BUFFER_TOO_SMALL || outputLength <= 0 {
      return (Int(status), cString(aqli_edge_runtime_last_error()))
    }

    var output = [CChar](repeating: 0, count: outputLength)
    status = output.withUnsafeMutableBufferPointer { outputPointer in
      format.withCString { formatPointer in
        modelPath.withCString { modelPathPointer in
          mode.withCString { modePointer in
            aqli_edge_runtime_adapter_diagnostics(
              formatPointer,
              modelPathPointer,
              modePointer,
              outputPointer.baseAddress,
              &outputLength
            )
          }
        }
      }
    }
    if status != AQLI_EDGE_OK {
      return (Int(status), cString(aqli_edge_runtime_last_error()))
    }
    return (AQLI_EDGE_OK, String(cString: output))
  }

  private static func nativeDelegateStatuses() -> [String: (linked: Bool, runnable: Bool)] {
    let raw = cString(aqli_edge_runtime_delegates_json())
    guard let data = raw.data(using: .utf8),
      let delegates = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]
    else {
      return [:]
    }

    var statuses: [String: (linked: Bool, runnable: Bool)] = [:]
    for delegate in delegates {
      let kind = delegate["kind"] as? String ?? ""
      let format = delegate["format"] as? String ?? ""
      let status = (
        linked: boolValue(delegate["linked"]),
        runnable: boolValue(delegate["runnable"])
      )
      if kind == "litert" || format == "litert" {
        statuses["litert"] = status
      } else if kind == "onnx" || format == "onnx" {
        statuses["onnx"] = status
      }
    }
    return statuses
  }

  private static func boolValue(_ value: Any?) -> Bool {
    if let value = value as? Bool {
      return value
    }
    if let value = value as? NSNumber {
      return value.boolValue
    }
    if let value = value as? String {
      let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
      return normalized == "true" || normalized == "1" || normalized == "yes"
    }
    return false
  }

  private static func statusCode(_ status: Int) -> String {
    switch status {
    case AQLI_EDGE_ERROR_INVALID_ARGUMENT:
      return "AQLI_EDGE_INVALID_ARGUMENT"
    case AQLI_EDGE_ERROR_UNSUPPORTED_FORMAT:
      return "AQLI_EDGE_UNSUPPORTED_FORMAT"
    case AQLI_EDGE_ERROR_BACKEND_NOT_LINKED:
      return "AQLI_EDGE_BACKEND_NOT_LINKED"
    case AQLI_EDGE_ERROR_UNSUPPORTED_FEATURE:
      return "AQLI_EDGE_UNSUPPORTED_FEATURE"
    case AQLI_EDGE_ERROR_DELEGATE_NOT_READY:
      return "AQLI_EDGE_DELEGATE_NOT_READY"
    default:
      return "AQLI_EDGE_ERROR_\(status)"
    }
  }

  private static func withOptionalCString<T>(
    _ value: String?,
    _ body: (UnsafePointer<CChar>?) -> T
  ) -> T {
    guard let value = value, !value.isEmpty else {
      return body(nil)
    }
    return value.withCString { pointer in
      body(pointer)
    }
  }

  private static func cString(_ pointer: UnsafePointer<CChar>?) -> String {
    guard let pointer = pointer else {
      return ""
    }
    return String(cString: pointer)
  }

  private static func profileFromJson(_ raw: String) -> [String: Any]? {
    guard let data = raw.data(using: .utf8),
      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      !json.isEmpty
    else {
      return nil
    }
    let sidecars = jsonStringList(json["modelSidecarFiles"])
    return [
      "runtimeTarget": json["runtimeTarget"] as? String ?? "mobile",
      "pluginPath": json["pluginPath"] as? String ?? "mobile/aqli_edge",
      "modelFormats": jsonStringList(json["modelFormats"]),
      "mobileFeatures": jsonStringList(json["mobileFeatures"]),
      "modelSidecarFiles": sidecars.isEmpty ? defaultModelSidecarFiles : sidecars
    ]
  }

  private static func jsonStringList(_ value: Any?) -> [String] {
    guard let array = value as? [Any] else {
      return []
    }
    return array.compactMap { item in
      let text = "\(item)".trimmingCharacters(in: .whitespacesAndNewlines)
      return text.isEmpty ? nil : text
    }
  }

  private static func csvList(_ csv: String) -> [String] {
    csv.split(separator: ",")
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty }
  }
}
