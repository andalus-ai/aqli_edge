cmake_minimum_required(VERSION 3.10)

project(aqli_edge_runtime_android LANGUAGES C)

set(AQLI_EDGE_NATIVE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../../../../native")
option(AQLI_EDGE_ENABLE_LITERT_RUNTIME
       "Mark the packaged LiteRT native runtime as available" OFF)
option(AQLI_EDGE_ENABLE_LITERT_TEXT_GENERATION
       "Enable the LiteRT text generation adapter" OFF)
option(AQLI_EDGE_ENABLE_ONNX_RUNTIME
       "Mark the packaged ONNX native runtime as available" OFF)
option(AQLI_EDGE_ENABLE_ONNX_TEXT_GENERATION
       "Enable the ONNX text generation adapter" OFF)

set(AQLI_EDGE_RUNTIME_DEFINES AQLI_EDGE_RUNTIME_BUILD)
if(AQLI_EDGE_ENABLE_LITERT_RUNTIME)
  list(APPEND AQLI_EDGE_RUNTIME_DEFINES AQLI_EDGE_ENABLE_LITERT_RUNTIME)
endif()
if(AQLI_EDGE_ENABLE_LITERT_TEXT_GENERATION)
  list(APPEND AQLI_EDGE_RUNTIME_DEFINES
       AQLI_EDGE_ENABLE_LITERT_TEXT_GENERATION)
endif()
if(AQLI_EDGE_ENABLE_ONNX_RUNTIME)
  list(APPEND AQLI_EDGE_RUNTIME_DEFINES AQLI_EDGE_ENABLE_ONNX_RUNTIME)
endif()
if(AQLI_EDGE_ENABLE_ONNX_TEXT_GENERATION)
  list(APPEND AQLI_EDGE_RUNTIME_DEFINES AQLI_EDGE_ENABLE_ONNX_TEXT_GENERATION)
endif()

add_library(aqli_edge_runtime SHARED
  "${AQLI_EDGE_NATIVE_DIR}/src/aqli_edge_runtime.c"
  "aqli_edge_jni.c"
)

target_compile_definitions(aqli_edge_runtime PRIVATE
  ${AQLI_EDGE_RUNTIME_DEFINES}
)

target_include_directories(aqli_edge_runtime PRIVATE
  "${AQLI_EDGE_NATIVE_DIR}/generated/include"
  "${AQLI_EDGE_NATIVE_DIR}/include"
)

find_library(log-lib log)
target_link_libraries(aqli_edge_runtime ${log-lib} ${CMAKE_DL_LIBS})
