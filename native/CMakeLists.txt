cmake_minimum_required(VERSION 3.10)
project(aqli_edge_runtime C)

set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)

option(AQLI_EDGE_ENABLE_LITERT_RUNTIME "Enable packaged LiteRT runtime diagnostics" OFF)
option(AQLI_EDGE_ENABLE_LITERT_TEXT_GENERATION "Enable runnable LiteRT text generation adapter" OFF)
option(AQLI_EDGE_ENABLE_ONNX_RUNTIME "Enable packaged ONNX runtime diagnostics" OFF)
option(AQLI_EDGE_ENABLE_ONNX_TEXT_GENERATION "Enable runnable ONNX text generation adapter" OFF)

add_library(aqli_edge_runtime SHARED src/aqli_edge_runtime.c)

find_package(Threads REQUIRED)
target_link_libraries(aqli_edge_runtime PRIVATE Threads::Threads)

target_include_directories(aqli_edge_runtime PUBLIC include)
if(AQLI_EDGE_GENERATED_INCLUDE_DIR)
    target_include_directories(aqli_edge_runtime PUBLIC ${AQLI_EDGE_GENERATED_INCLUDE_DIR})
endif()

foreach(feature
    AQLI_EDGE_ENABLE_LITERT_RUNTIME
    AQLI_EDGE_ENABLE_LITERT_TEXT_GENERATION
    AQLI_EDGE_ENABLE_ONNX_RUNTIME
    AQLI_EDGE_ENABLE_ONNX_TEXT_GENERATION)
    if(${feature})
        target_compile_definitions(aqli_edge_runtime PRIVATE ${feature})
    endif()
endforeach()

if(UNIX AND NOT APPLE)
    target_link_libraries(aqli_edge_runtime PRIVATE dl)
endif()

enable_testing()
add_executable(aqli_edge_runtime_smoke test/aqli_edge_runtime_smoke.c)
target_link_libraries(aqli_edge_runtime_smoke PRIVATE aqli_edge_runtime)
add_test(NAME aqli_edge_runtime_smoke COMMAND aqli_edge_runtime_smoke)

add_executable(aqli_edge_runtime_tokenizer_test test/aqli_edge_runtime_tokenizer_test.c)
target_include_directories(aqli_edge_runtime_tokenizer_test PRIVATE include)
if(AQLI_EDGE_GENERATED_INCLUDE_DIR)
    target_include_directories(aqli_edge_runtime_tokenizer_test PRIVATE ${AQLI_EDGE_GENERATED_INCLUDE_DIR})
endif()
foreach(feature
    AQLI_EDGE_ENABLE_LITERT_RUNTIME
    AQLI_EDGE_ENABLE_LITERT_TEXT_GENERATION
    AQLI_EDGE_ENABLE_ONNX_RUNTIME
    AQLI_EDGE_ENABLE_ONNX_TEXT_GENERATION)
    if(${feature})
        target_compile_definitions(aqli_edge_runtime_tokenizer_test PRIVATE ${feature})
    endif()
endforeach()
if(UNIX AND NOT APPLE)
    target_link_libraries(aqli_edge_runtime_tokenizer_test PRIVATE dl)
endif()
target_link_libraries(aqli_edge_runtime_tokenizer_test PRIVATE Threads::Threads)
add_test(NAME aqli_edge_runtime_tokenizer_test COMMAND aqli_edge_runtime_tokenizer_test)

install(TARGETS aqli_edge_runtime DESTINATION lib)
install(FILES include/aqli_edge_runtime.h DESTINATION include)

if(NOT WIN32)
    add_executable(aqli_edge_runtime_loader_test test/aqli_edge_runtime_loader_test.c)
    target_link_libraries(aqli_edge_runtime_loader_test PRIVATE aqli_edge_runtime)
    add_test(NAME aqli_edge_runtime_loader_test COMMAND aqli_edge_runtime_loader_test)

    add_library(aqli_edge_litert_incomplete_stub SHARED test/litert_incomplete_stub.c)
    add_executable(aqli_edge_runtime_litert_probe_test test/aqli_edge_runtime_litert_probe_test.c)
    target_link_libraries(aqli_edge_runtime_litert_probe_test PRIVATE aqli_edge_runtime)
    add_dependencies(aqli_edge_runtime_litert_probe_test aqli_edge_litert_incomplete_stub)
    add_test(
        NAME aqli_edge_runtime_litert_probe_test
        COMMAND aqli_edge_runtime_litert_probe_test $<TARGET_FILE:aqli_edge_litert_incomplete_stub>)
endif()

# This opt-in test requires a locally provisioned model. It is deliberately
# separate from host bridge smoke tests so mock:// / memory:// bridge success
# can never be mistaken for real LiteRT inference.
if(AQLI_EDGE_ENABLE_LITERT_TEXT_GENERATION)
    add_executable(aqli_edge_runtime_litert_inference_test
        test/aqli_edge_runtime_litert_inference_test.c)
    target_include_directories(aqli_edge_runtime_litert_inference_test PRIVATE include)
    target_link_libraries(aqli_edge_runtime_litert_inference_test PRIVATE aqli_edge_runtime)
    add_test(
        NAME aqli_edge_runtime_litert_inference_test
        COMMAND aqli_edge_runtime_litert_inference_test)
    set_tests_properties(aqli_edge_runtime_litert_inference_test PROPERTIES
        SKIP_RETURN_CODE 77)
endif()

add_executable(aqli_edge_runtime_session_lifecycle_test
    test/aqli_edge_runtime_session_lifecycle_test.c)
target_include_directories(aqli_edge_runtime_session_lifecycle_test PRIVATE include)
target_link_libraries(aqli_edge_runtime_session_lifecycle_test PRIVATE aqli_edge_runtime)
add_test(
    NAME aqli_edge_runtime_session_lifecycle_test
    COMMAND aqli_edge_runtime_session_lifecycle_test)
