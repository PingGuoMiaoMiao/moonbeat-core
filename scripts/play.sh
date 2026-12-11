#!/usr/bin/env bash
# MoonBeat Web Demo launcher (Git Bash / Linux / macOS)
# Builds the MoonBit -> JS kernel, starts a local server, and opens the game.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

echo "== Building MoonBit -> JS kernel =="
moon build web --target js --release
cp _build/js/release/build/web/web.js web/public/web.js
# Convert the Phi fixture into an RPE chart (fixtures/playable.rpe.json +
# web/public/chart-rpe.js). The page is rendered by the ported phira core,
# which consumes RPE, so this step is required.
node scripts/phi-to-rpe.mjs
# phira's default respack is fetched, not redistributed; failure is non-fatal.
node scripts/fetch-respack.mjs || echo "WARN: respack fetch failed, using vector fallback."

PORT=8765
URL="http://127.0.0.1:$PORT/index.html"
echo "== Serving $URL =="

# Open a dedicated app window if a browser is available (best-effort).
if command -v google-chrome >/dev/null 2>&1; then
  (google-chrome "--app=$URL" --window-size=560,780 >/dev/null 2>&1 &) || true
elif command -v chromium >/dev/null 2>&1; then
  (chromium "--app=$URL" --window-size=560,780 >/dev/null 2>&1 &) || true
fi

# Zero-dependency Node server (no system Python required).
node scripts/serve.mjs "$PORT" web/public
