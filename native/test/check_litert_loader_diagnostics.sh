#!/usr/bin/env bash
set -euo pipefail

source_file="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/src/aqli_edge_runtime.c"

required_symbols=(
  LiteRtCreateModelFromBuffer
  LiteRtDestroyModel
  LiteRtCreateEnvironment
  LiteRtDestroyEnvironment
  LiteRtCreateOptions
  LiteRtDestroyOptions
  LiteRtSetOptionsHardwareAccelerators
  LiteRtCreateCompiledModel
  LiteRtDestroyCompiledModel
  LiteRtGetNumModelSignatures
  LiteRtGetModelSignature
  LiteRtGetSignatureKey
  LiteRtGetNumSignatureInputs
  LiteRtGetNumSignatureOutputs
  LiteRtGetSignatureInputName
  LiteRtGetSignatureOutputName
  LiteRtGetSignatureInputTensorByIndex
  LiteRtGetSignatureOutputTensorByIndex
  LiteRtGetRankedTensorType
  LiteRtGetCompiledModelInputBufferRequirements
  LiteRtGetCompiledModelOutputBufferRequirements
  LiteRtCreateManagedTensorBufferFromRequirements
  LiteRtDestroyTensorBuffer
  LiteRtLockTensorBuffer
  LiteRtUnlockTensorBuffer
  LiteRtGetTensorBufferSize
  LiteRtRunCompiledModel
)

for symbol in "${required_symbols[@]}"; do
  if ! grep -Fq "\"$symbol\"" "$source_file"; then
    echo "Missing LiteRT diagnostic mapping for $symbol" >&2
    exit 1
  fi
done

grep -Fq "LiteRT C API compatibility failure: missing required symbol %s" "$source_file"
if grep -Fq "LiteRT C API symbols required for decode invocation are missing" "$source_file"; then
  echo "Generic LiteRT missing-symbol diagnostic is still present" >&2
  exit 1
fi

echo "LiteRT required-symbol diagnostic contract passed"
