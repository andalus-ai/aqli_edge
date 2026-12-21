import Cocoa
import FlutterMacOS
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

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "aqli_edge", binaryMessenger: registrar.messenger)
    let instance = AqliEdgePlugin()
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  deinit {
    closeCachedNativeModel()
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "getPlatformVersion":
      result("macOS " + ProcessInfo.processInfo.operatingSystemVersionString)
    case "getRuntimeProfile":
      result(Self.runtimeProfile)
    case "getNativeRuntimeInfo":
      result(Self.nativeRuntimeInfo(host: "macos"))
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
    info["libraryPath"] = "macos/Libraries/libaqli_edge_runtime.dylib"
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
    nativeModelQueue.sync {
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
    nativeModelQueue.sync {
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
