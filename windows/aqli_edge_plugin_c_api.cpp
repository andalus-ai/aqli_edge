#include "include/aqli_edge/aqli_edge_plugin_c_api.h"

#include <flutter/plugin_registrar_windows.h>

#include "aqli_edge_plugin.h"

void AqliEdgePluginCApiRegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar) {
  aqli_edge::AqliEdgePlugin::RegisterWithRegistrar(
      flutter::PluginRegistrarManager::GetInstance()
          ->GetRegistrar<flutter::PluginRegistrarWindows>(registrar));
}
