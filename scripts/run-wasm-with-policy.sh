#!/bin/sh
# Run the wasm CLI demo through moonrun with a sandbox policy that grants
# read access to the fixtures directory. This proves the wasm backend's file IO
# is real host access provided by moonrun, and shows how to scope it explicitly.
#
# Usage:
#   sh scripts/run-wasm-with-policy.sh [chart.json]
# Default chart: fixtures/mini.phi.json
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$ROOT"

CHART=${1:-fixtures/mini.phi.json}
WASM="_build/wasm/debug/build/cmd/judge/judge.wasm"
POLICY=".wasm-policy.tmp.json"

# Locate moonrun: PATH first, then standard MoonBit install locations.
MOONRUN=$(command -v moonrun 2>/dev/null || true)
if [ -z "$MOONRUN" ]; then
  for candidate in "$HOME/.moon/bin/moonrun.exe" "$HOME/.moon/bin/moonrun"; do
    if [ -x "$candidate" ]; then
      MOONRUN=$candidate
      break
    fi
  done
fi
if [ -z "$MOONRUN" ]; then
  echo "error: moonrun not found (install MoonBit or add it to PATH)" >&2
  exit 1
fi

# Ensure the wasm artifact exists.
moon build --target wasm

# fs.read roots are resolved relative to the policy file, which lives at the
# project root here, so "fixtures" maps to <project-root>/fixtures.
cat > "$POLICY" <<'EOF'
{
  "fs": { "read": ["fixtures"] }
}
EOF
trap 'rm -f "$POLICY"' EXIT INT TERM

echo "runtime : $MOONRUN"
echo "module  : $WASM"
echo "policy  : fs.read = [fixtures]"
echo "chart   : $CHART"
echo "---"
"$MOONRUN" --policy "$POLICY" "$WASM" "$CHART"
