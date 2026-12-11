# MoonBeat Web Demo launcher (Windows / PowerShell)
# Builds the MoonBit -> JS kernel, starts a local static server, and opens the
# game in a dedicated Chrome/Edge window (--app = chromeless GUI window).
#
# Usage:
#   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\play.ps1
# Press Ctrl+C in this window to stop the server when you close the game.

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
Write-Host "== MoonBeat Core: building MoonBit -> JS kernel =="
moon build web --target js --release
if ($LASTEXITCODE -ne 0) { throw 'moon build failed.' }

# Refresh the iife bundle consumed by the page.
Copy-Item `
  '_build/js/release/build/web/web.js' `
  'web/public/web.js' -Force

# Convert the Phi fixture into an RPE chart (fixtures/playable.rpe.json +
# web/public/chart-rpe.js). The page is rendered by the ported phira core,
# which consumes RPE, so this step is required.
node scripts/phi-to-rpe.mjs
if ($LASTEXITCODE -ne 0) { throw 'chart conversion failed.' }

# Fetch phira's default respack artwork (click/drag/flick/hold/hit_fx). These
# textures are not redistributed with this repo, so the demo fetches them once.
# A failure is non-fatal: the renderer falls back to vector art.
node scripts/fetch-respack.mjs
if ($LASTEXITCODE -ne 0) { Write-Host 'WARN: respack fetch failed, using vector fallback.' }

$port = 8765
$url = "http://127.0.0.1:$port/index.html"

# Pick a browser: Chrome first, then Edge.
$browser = $null
foreach ($c in @(
    (Join-Path ${env:ProgramFiles} 'Google\Chrome\Application\chrome.exe'),
    (Join-Path ${env:ProgramFiles(x86)} 'Google\Chrome\Application\chrome.exe'),
    (Join-Path ${env:ProgramFiles(x86)} 'Microsoft\Edge\Application\msedge.exe'),
    (Join-Path ${env:ProgramFiles} 'Microsoft\Edge\Application\msedge.exe')
)) {
    if ($c -and (Test-Path $c)) { $browser = $c; break }
}

Write-Host "== Serving $url =="
Write-Host "== Browser: $browser =="
if (-not $browser) { throw 'Neither Chrome nor Edge found. Open the URL manually.' }

Start-Process $browser -ArgumentList @(
    "--app=$url",
    '--window-size=560,780',
    '--disable-extensions',
    '--no-first-run'
)

# Serve in the foreground so Ctrl+C cleanly stops it. Uses the bundled
# zero-dependency Node server, so a system Python is not required.
node scripts/serve.mjs $port 'web/public'
