#include "include/aqli_edge/aqli_edge_plugin.h"

#include <flutter_linux/flutter_linux.h>
#include <gtk/gtk.h>
#include <sys/utsname.h>

#include <cstring>
#include <string>
#include <vector>

#include "aqli_edge_plugin_private.h"
#include "aqli_edge_runtime.h"

#define AQLI_EDGE_PLUGIN(obj)                                                \
  (G_TYPE_CHECK_INSTANCE_CAST((obj), aqli_edge_plugin_get_type(),            \
                              AqliEdgePlugin))

struct _AqliEdgePlugin {
  GObject parent_instance;
};

G_DEFINE_TYPE(AqliEdgePlugin, aqli_edge_plugin, g_object_get_type())

static FlValue *list_from_csv(const char *csv) {
  FlValue *result = fl_value_new_list();
  if (csv == nullptr) {
    return result;
  }

  std::string values(csv);
  size_t start = 0;
  while (start <= values.size()) {
    size_t end = values.find(',', start);
    std::string item = values.substr(
        start, end == std::string::npos ? std::string::npos : end - start);
    if (!item.empty()) {
      fl_value_append_take(result, fl_value_new_string(item.c_str()));
    }
    if (end == std::string::npos) {
      break;
    }
    start = end + 1;
  }
  return result;
}

// Called when a method call is received from Flutter.
static void aqli_edge_plugin_handle_method_call(AqliEdgePlugin *self,
                                                  FlMethodCall *method_call) {
  g_autoptr(FlMethodResponse) response = nullptr;

  const gchar *method = fl_method_call_get_name(method_call);

  if (strcmp(method, "getPlatformVersion") == 0) {
    response = get_platform_version();
  } else if (strcmp(method, "getRuntimeProfile") == 0) {
    response = get_runtime_profile();
  } else if (strcmp(method, "getNativeRuntimeInfo") == 0) {
    response = get_native_runtime_info();
  } else if (strcmp(method, "getNativeDelegates") == 0) {
    g_autoptr(FlValue) result =
        fl_value_new_string(aqli_edge_runtime_delegates_json());
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(result));
  } else if (strcmp(method, "runText") == 0) {
    FlValue *args = fl_method_call_get_args(method_call);
    const gchar *prompt = "";
    const gchar *format = "litert";
    const gchar *model_path = "memory://example-model";
    if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
      FlValue *prompt_value = fl_value_lookup_string(args, "prompt");
      FlValue *format_value = fl_value_lookup_string(args, "format");
      FlValue *model_path_value = fl_value_lookup_string(args, "modelPath");
      if (prompt_value != nullptr &&
          fl_value_get_type(prompt_value) == FL_VALUE_TYPE_STRING) {
        prompt = fl_value_get_string(prompt_value);
      }
      if (format_value != nullptr &&
          fl_value_get_type(format_value) == FL_VALUE_TYPE_STRING) {
        format = fl_value_get_string(format_value);
      }
      if (model_path_value != nullptr &&
          fl_value_get_type(model_path_value) == FL_VALUE_TYPE_STRING) {
        model_path = fl_value_get_string(model_path_value);
      }
    }

    uint64_t handle = 0;
    size_t out_len = 0;
    int status = aqli_edge_runtime_open_model(format, model_path, &handle);
    if (status == AQLI_EDGE_OK) {
      status =
          aqli_edge_runtime_infer_text(handle, prompt, nullptr, &out_len);
    }
    std::string output;
    if (status == AQLI_EDGE_ERROR_BUFFER_TOO_SMALL) {
      std::vector<char> buffer(out_len);
      status = aqli_edge_runtime_infer_text(handle, prompt, buffer.data(),
                                              &out_len);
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
    g_autoptr(FlValue) result = fl_value_new_string(output.c_str());
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(result));
  } else {
    response = FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  }

  fl_method_call_respond(method_call, response, nullptr);
}

FlMethodResponse *get_platform_version() {
  struct utsname uname_data = {};
  uname(&uname_data);
  g_autofree gchar *version = g_strdup_printf("Linux %s", uname_data.version);
  g_autoptr(FlValue) result = fl_value_new_string(version);
  return FL_METHOD_RESPONSE(fl_method_success_response_new(result));
}

FlMethodResponse *get_runtime_profile() {
  g_autoptr(FlValue) result = fl_value_new_map();
  fl_value_set_string_take(result, "runtimeTarget",
                           fl_value_new_string("mobile"));
  fl_value_set_string_take(result, "pluginPath",
                           fl_value_new_string("mobile/aqli_edge"));

  fl_value_set_string_take(
      result, "modelFormats",
      list_from_csv(aqli_edge_runtime_model_formats_csv()));
  fl_value_set_string_take(
      result, "mobileFeatures",
      list_from_csv(aqli_edge_runtime_mobile_features_csv()));

  return FL_METHOD_RESPONSE(fl_method_success_response_new(result));
}

FlMethodResponse *get_native_runtime_info() {
  g_autoptr(FlValue) result = fl_value_new_map();
  fl_value_set_string_take(result, "runtime",
                           fl_value_new_string("aqli_edge_native"));
  fl_value_set_string_take(result, "version",
                           fl_value_new_string(aqli_edge_runtime_version()));
  fl_value_set_string_take(result, "host", fl_value_new_string("linux"));
  fl_value_set_string_take(
      result, "buildProfile",
      fl_value_new_string(aqli_edge_runtime_build_profile()));
  fl_value_set_string_take(result, "libraryPath",
                           fl_value_new_string("linked-into-plugin"));
  fl_value_set_string_take(
      result, "headerPath",
      fl_value_new_string("native/include/aqli_edge_runtime.h"));
  fl_value_set_string_take(result, "compiled", fl_value_new_bool(TRUE));

  fl_value_set_string_take(
      result, "modelFormats",
      list_from_csv(aqli_edge_runtime_model_formats_csv()));
  fl_value_set_string_take(
      result, "mobileFeatures",
      list_from_csv(aqli_edge_runtime_mobile_features_csv()));

  return FL_METHOD_RESPONSE(fl_method_success_response_new(result));
}

static void aqli_edge_plugin_dispose(GObject *object) {
  G_OBJECT_CLASS(aqli_edge_plugin_parent_class)->dispose(object);
}

static void aqli_edge_plugin_class_init(AqliEdgePluginClass *klass) {
  G_OBJECT_CLASS(klass)->dispose = aqli_edge_plugin_dispose;
}

static void aqli_edge_plugin_init(AqliEdgePlugin *self) {}

static void method_call_cb(FlMethodChannel *channel, FlMethodCall *method_call,
                           gpointer user_data) {
  AqliEdgePlugin *plugin = AQLI_EDGE_PLUGIN(user_data);
  aqli_edge_plugin_handle_method_call(plugin, method_call);
}

void aqli_edge_plugin_register_with_registrar(FlPluginRegistrar *registrar) {
  AqliEdgePlugin *plugin =
      AQLI_EDGE_PLUGIN(g_object_new(aqli_edge_plugin_get_type(), nullptr));

  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  g_autoptr(FlMethodChannel) channel =
      fl_method_channel_new(fl_plugin_registrar_get_messenger(registrar),
                            "aqli_edge", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      channel, method_call_cb, g_object_ref(plugin), g_object_unref);

  g_object_unref(plugin);
}
