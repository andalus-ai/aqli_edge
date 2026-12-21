import Flutter
import Foundation

/// iOS provider for the versioned Aqli Edge capability contract.
///
/// This provider intentionally fails closed: the iOS LiteRT/ONNX native
/// delegates are not yet wired into this plugin target, so it reports no
/// runnable operations until the builder packages and verifies those adapters.
public final class AqliEdgePlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "aqli_edge", binaryMessenger: registrar.messenger())
    let instance = AqliEdgePlugin()
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "getPlatformVersion":
      result("iOS " + ProcessInfo.processInfo.operatingSystemVersionString)
    case "getCapabilityManifest":
      result(capabilityManifest())
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func capabilityManifest() -> [String: Any] {
    let architecture: String
    #if arch(arm64)
    architecture = "arm64"
    #elseif arch(x86_64)
    architecture = "x86_64"
    #else
    architecture = "unknown"
    #endif

    let backends: [[String: Any]] = [
      backend("litert"),
      backend("litert-lm"),
      backend("onnx-runtime")
    ]

    return [
      "schemaVersion": 1,
      "runtime": [
        "name": "aqli_edge",
        "version": "0.0.0",
        "origin": "ios-native-provider"
      ],
      "target": [
        "platform": "ios",
        "abis": [architecture],
        "minimumOsVersion": "13.0"
      ],
      "formats": [
        ["id": "litert", "policy": "execution-priority", "extensions": [".litertlm", ".litert", ".tflite", ".task"]],
        ["id": "onnx", "policy": "execution-priority", "extensions": [".onnx"]],
        ["id": "safetensors", "policy": "import-only", "extensions": [".safetensors"]],
        ["id": "gguf", "policy": "deferred", "extensions": [".gguf"]]
      ],
      "backends": backends,
      "operations": [],
      "artifacts": []
    ]
  }

  private func backend(_ identifier: String) -> [String: Any] {
    return [
      "id": identifier,
      "linked": false,
      "packaged": false,
      "verified": false,
      "version": NSNull(),
      "accelerators": []
    ]
  }
}
