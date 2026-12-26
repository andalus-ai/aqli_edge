#ifndef AQLI_EDGE_RUNTIME_CONFIG_H_
#define AQLI_EDGE_RUNTIME_CONFIG_H_

#define AQLI_EDGE_PROFILE_JSON "{\"runtimeTarget\":\"mobile\",\"pluginPath\":\".\",\"modelFormats\":[\"litert\", \"onnx\"],\"mobileFeatures\":[\"text\", \"speech-to-text\", \"vision\"],\"modelSidecarFiles\":[\"tokenizer.json\", \"tokenizer_config.json\", \"special_tokens_map.json\", \"generation_config.json\", \"config.json\"]}"
#define AQLI_EDGE_MODEL_FORMATS_CSV "litert,onnx"
#define AQLI_EDGE_MOBILE_FEATURES_CSV "text,speech-to-text,vision"
#define AQLI_EDGE_BUILD_PROFILE "release"

#endif  // AQLI_EDGE_RUNTIME_CONFIG_H_
