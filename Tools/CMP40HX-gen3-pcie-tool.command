#!/bin/bash
# Build (if needed) and run the macOS CMP40HX PCIe Gen3 speed tool.
#   CMP40HX-gen3-pcie-tool.command            -> status (read-only)
#   CMP40HX-gen3-pcie-tool.command gen3       -> request Gen2 then Gen3 via RM
#   CMP40HX-gen3-pcie-tool.command gen2|gen1  -> request one speed
#   CMP40HX-gen3-pcie-tool.command speed 2 3  -> explicit sequence
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
BIN="${CMP_GEN3_BIN:-/tmp/CMP40HX-gen3-pcie-tool}"
SRC="$HERE/CMP40HX-gen3-pcie-tool.c"
if [ ! -x "$BIN" ] || [ "$SRC" -nt "$BIN" ]; then
  xcrun clang -arch x86_64 -O2 -Wall -Wextra -o "$BIN" "$SRC" \
    -framework IOKit -framework CoreFoundation
fi
if [ "$#" -eq 0 ]; then set -- status; fi
exec "$BIN" "$@"
