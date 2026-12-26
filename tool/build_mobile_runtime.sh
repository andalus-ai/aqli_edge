#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
build_root="${AQLI_EDGE_BUILD_DIR:-$repo_root/build/mobile}"
mode="${1:-all}"
abis="${AQLI_EDGE_ANDROID_ABIS:-arm64-v8a,armeabi-v7a,x86_64}"
android_platform="${AQLI_EDGE_ANDROID_PLATFORM:-android-24}"
ndk_root="${ANDROID_NDK_HOME:-${ANDROID_NDK_ROOT:-}}"

usage() {
  cat <<'USAGE'
Usage: tool/build_mobile_runtime.sh [all|host|android]

Environment:
  AQLI_EDGE_BUILD_DIR       Output directory (default: build/mobile)
  AQLI_EDGE_ANDROID_ABIS    Comma-separated Android ABIs
  ANDROID_NDK_HOME          Android NDK root (or ANDROID_NDK_ROOT)
  AQLI_EDGE_ANDROID_PLATFORM Android API target (default: android-24)

This script builds only the AQLI Edge native bridge. LiteRT and ONNX Runtime
libraries are supplied separately by explicit, version-pinned dependency
configuration; a bridge build never claims that either backend is packaged
or runnable.
USAGE
}

build_host() {
  command -v cmake >/dev/null || { echo "cmake is required" >&2; exit 1; }
  local dir="$build_root/host"
  cmake -S "$repo_root/native" -B "$dir" -DCMAKE_BUILD_TYPE=Release
  cmake --build "$dir" --parallel
  ctest --test-dir "$dir" --output-on-failure
}

build_android() {
  command -v cmake >/dev/null || { echo "cmake is required" >&2; exit 1; }
  if [[ -z "$ndk_root" || ! -f "$ndk_root/build/cmake/android.toolchain.cmake" ]]; then
    echo "Set ANDROID_NDK_HOME or ANDROID_NDK_ROOT to a valid Android NDK." >&2
    exit 1
  fi
  IFS=',' read -r -a targets <<< "$abis"
  for abi in "${targets[@]}"; do
    [[ -n "$abi" ]] || continue
    local dir="$build_root/android/$abi"
    cmake -S "$repo_root/android/src/main/cpp" -B "$dir" \
      -DCMAKE_TOOLCHAIN_FILE="$ndk_root/build/cmake/android.toolchain.cmake" \
      -DANDROID_ABI="$abi" \
      -DANDROID_PLATFORM="$android_platform" \
      -DCMAKE_BUILD_TYPE=Release
    cmake --build "$dir" --parallel
    test -f "$dir/libaqli_edge_runtime.so" || {
      echo "Missing native bridge output for Android ABI: $abi" >&2
      exit 1
    }
  done
}

case "$mode" in
  all) build_host; build_android ;;
  host) build_host ;;
  android) build_android ;;
  -h|--help|help) usage ;;
  *) usage >&2; exit 2 ;;
esac
