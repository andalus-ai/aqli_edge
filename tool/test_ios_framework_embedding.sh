#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PODSPEC="$ROOT/ios/aqli_edge.podspec"
DOC="$ROOT/docs/ios-runtime-framework-embedding.md"

test -f "$PODSPEC"
test -f "$DOC"
grep -q "Dir.glob(File.join(__dir__, 'Frameworks', '\*.xcframework'))" "$PODSPEC"
grep -q "s.vendored_frameworks = vendored_xcframeworks unless vendored_xcframeworks.empty?" "$PODSPEC"
grep -q "runtimeLinked" "$DOC"
grep -q "does not prove" "$DOC"
echo "iOS vendored framework embedding contract checks passed"
