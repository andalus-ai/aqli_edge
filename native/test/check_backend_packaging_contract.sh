#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
android_file="$repo_root/android/src/main/kotlin/tech/kayys/aqli_edge/AqliEdgePlugin.kt"
ios_file="$repo_root/ios/Classes/AqliEdgePlugin.swift"

grep -Fq 'File(directory, libraryName).isFile' "$android_file"
grep -Fq '"packaged" to packaged' "$android_file"
grep -Fq 'val available = linked && packaged' "$android_file"
if grep -Fq '"packaged" to linked' "$android_file"; then
  echo "Android still equates linkage with packaging" >&2
  exit 1
fi

grep -Fq 'private static func hasEmbeddedLiteRtFramework() -> Bool' "$ios_file"
grep -Fq '"packaged": isPackaged' "$ios_file"
grep -Fq 'let available = linked && packaged' "$ios_file"
if grep -Fq '"packaged": isLinked' "$ios_file"; then
  echo "iOS still equates linkage with packaging" >&2
  exit 1
fi

echo "Native backend packaging evidence contract passed"
