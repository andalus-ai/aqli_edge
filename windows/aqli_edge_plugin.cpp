#include "aqli_edge_plugin.h"

// This must be included before many other Windows headers.
#include <windows.h>

// For getPlatformVersion; remove unless needed for your plugin implementation.
#include <VersionHelpers.h>

#include <flutter/method_channel.h>
#include <flutter/plugin_registrar_windows.h>
#include <flutter/standard_method_codec.h>

#include <memory>
#include <sstream>
#include <string>
#include <vector>

#include "aqli_edge_runtime.h"

namespace aqli_edge {

flutter::EncodableList ListFromCsv(const char *csv) {
  flutter::EncodableList values;
  if (csv == nullptr) {
    return values;
  }

  std::string text(csv);
  size_t start = 0;
  while (start <= text.size()) {
    size_t end = text.find(',', start);
    std::string item = text.substr(
        start, end == std::string::npos ? std::string::npos : end - start);
    if (!item.empty()) {
      values.push_back(flutter::EncodableValue(item));
    }
    if (end == std::string::npos) {
      break;
    }
    start = end + 1;
  }
  return values;
}

// static
void AqliEdgePlugin::RegisterWithRegistrar(
    flutter::PluginRegistrarWindows *registrar) {
  auto channel =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          registrar->messenger(), "aqli_edge",
          &flutter::StandardMethodCodec::GetInstance());

  auto plugin = std::make_unique<AqliEdgePlugin>();

  channel->SetMethodCallHandler(
      [plugin_pointer = plugin.get()](const auto &call, auto result) {
        plugin_pointer->HandleMethodCall(call, std::move(result));
      });

  registrar->AddPlugin(std::move(plugin));
}

AqliEdgePlugin::AqliEdgePlugin() {}

AqliEdgePlugin::~AqliEdgePlugin() {}

void AqliEdgePlugin::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue> &method_call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  if (method_call.method_name().compare("getPlatformVersion") == 0) {
    std::ostringstream version_stream;
    version_stream << "Windows ";
    if (IsWindows10OrGreater()) {
      version_stream << "10+";
    } else if (IsWindows8OrGreater()) {
      version_stream << "8";
    } else if (IsWindows7OrGreater()) {
      version_stream << "7";
    }
    result->Success(flutter::EncodableValue(version_stream.str()));
  } else if (method_call.method_name().compare("getRuntimeProfile") == 0) {
    flutter::EncodableMap profile;
    profile[flutter::EncodableValue("runtimeTarget")] =
        flutter::EncodableValue("mobile");
    profile[flutter::EncodableValue("pluginPath")] =
        flutter::EncodableValue("mobile/aqli_edge");
    profile[flutter::EncodableValue("modelFormats")] = flutter::EncodableValue(
        ListFromCsv(aqli_edge_runtime_model_formats_csv()));
    profile[flutter::EncodableValue("mobileFeatures")] =
        flutter::EncodableValue(
            ListFromCsv(aqli_edge_runtime_mobile_features_csv()));
    result->Success(flutter::EncodableValue(profile));
  } else if (method_call.method_name().compare("getNativeRuntimeInfo") == 0) {
    flutter::EncodableMap info;
    info[flutter::EncodableValue("runtime")] =
        flutter::EncodableValue("aqli_edge_native");
    info[flutter::EncodableValue("version")] =
        flutter::EncodableValue(aqli_edge_runtime_version());
    info[flutter::EncodableValue("host")] = flutter::EncodableValue("windows");
    info[flutter::EncodableValue("buildProfile")] =
        flutter::EncodableValue(aqli_edge_runtime_build_profile());
    info[flutter::EncodableValue("libraryPath")] =
        flutter::EncodableValue("linked-into-plugin");
    info[flutter::EncodableValue("headerPath")] =
        flutter::EncodableValue("native/include/aqli_edge_runtime.h");
    info[flutter::EncodableValue("compiled")] = flutter::EncodableValue(true);
    info[flutter::EncodableValue("modelFormats")] = flutter::EncodableValue(
        ListFromCsv(aqli_edge_runtime_model_formats_csv()));
    info[flutter::EncodableValue("mobileFeatures")] = flutter::EncodableValue(
        ListFromCsv(aqli_edge_runtime_mobile_features_csv()));
    result->Success(flutter::EncodableValue(info));
  } else if (method_call.method_name().compare("getNativeDelegates") == 0) {
    result->Success(
        flutter::EncodableValue(aqli_edge_runtime_delegates_json()));
  } else if (method_call.method_name().compare("runText") == 0) {
    std::string prompt;
    std::string format = "litert";
    std::string model_path = "memory://example-model";
    const auto *arguments =
        std::get_if<flutter::EncodableMap>(method_call.arguments());
    if (arguments != nullptr) {
      auto prompt_it = arguments->find(flutter::EncodableValue("prompt"));
      auto format_it = arguments->find(flutter::EncodableValue("format"));
      auto model_path_it =
          arguments->find(flutter::EncodableValue("modelPath"));
      if (prompt_it != arguments->end()) {
        if (const auto *value = std::get_if<std::string>(&prompt_it->second)) {
          prompt = *value;
        }
      }
      if (format_it != arguments->end()) {
        if (const auto *value = std::get_if<std::string>(&format_it->second)) {
          format = *value;
        }
      }
      if (model_path_it != arguments->end()) {
        if (const auto *value =
                std::get_if<std::string>(&model_path_it->second)) {
          model_path = *value;
        }
      }
    }

    uint64_t handle = 0;
    size_t out_len = 0;
    int status = aqli_edge_runtime_open_model(format.c_str(),
                                                model_path.c_str(), &handle);
    if (status == AQLI_EDGE_OK) {
      status = aqli_edge_runtime_infer_text(handle, prompt.c_str(), nullptr,
                                              &out_len);
    }
    std::string output;
    if (status == AQLI_EDGE_ERROR_BUFFER_TOO_SMALL) {
      std::vector<char> buffer(out_len);
      status = aqli_edge_runtime_infer_text(handle, prompt.c_str(),
                                              buffer.data(), &out_len);
      if (status == AQLI_EDGE_OK) {
        output.assign(buffer.data());
      }
    }
    if (handle != 0) {
      aqli_edge_runtime_close_model(handle);
    }
    if (status != AQLI_EDGE_OK) {
      output = aqli_edge_runtime_last_error();
    }
    result->Success(flutter::EncodableValue(output));
  } else {
    result->NotImplemented();
  }
}

} // namespace aqli_edge
