#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
versions="$repo_root/android/gradle/libs.versions.toml"
gradle="$repo_root/android/build.gradle.kts"

grep -Fq 'litert = "2.5.0"' "$versions"
grep -Fq 'onnxruntime = "1.32.0"' "$versions"
grep -Fq 'module = "com.google.ai.edge.litert:litert", version.ref = "litert"' "$versions"
grep -Fq 'module = "com.microsoft.onnxruntime:onnxruntime-android", version.ref = "onnxruntime"' "$versions"
grep -Fq 'implementation(libs.litert.android)' "$gradle"
grep -Fq 'implementation(libs.onnxruntime.android)' "$gradle"
if grep -Eq 'litert(:|-)android.*(latest\.release|\+)|onnxruntime-android.*(latest\.release|\+)' "$gradle" "$versions"; then
  echo "Dynamic Android runtime dependency selector is forbidden." >&2
  exit 1
fi

echo "Android LiteRT and ONNX Runtime dependency pins are explicit."
