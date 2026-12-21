#ifndef FLUTTER_PLUGIN_AQLI_EDGE_PLUGIN_H_
#define FLUTTER_PLUGIN_AQLI_EDGE_PLUGIN_H_

#include <flutter/method_channel.h>
#include <flutter/plugin_registrar_windows.h>

#include <memory>

namespace aqli_edge {

class AqliEdgePlugin : public flutter::Plugin {
 public:
  static void RegisterWithRegistrar(flutter::PluginRegistrarWindows *registrar);

  AqliEdgePlugin();

  virtual ~AqliEdgePlugin();

  // Disallow copy and assign.
  AqliEdgePlugin(const AqliEdgePlugin&) = delete;
  AqliEdgePlugin& operator=(const AqliEdgePlugin&) = delete;

  // Called when a method is called on this plugin's channel from Dart.
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue> &method_call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
};

}  // namespace aqli_edge

#endif  // FLUTTER_PLUGIN_AQLI_EDGE_PLUGIN_H_
