# Run the wasm CLI demo through moonrun with a sandbox policy that grants
# read access to the fixtures directory. PowerShell native counterpart of
# run-wasm-with-policy.sh, for Windows users who do not have `sh` on PATH.
#
# Usage (from anywhere):
#   powershell -File C:/Users/chen/WorkBuddy/2026-12-10-10-25-17/moonbeat-core/scripts/run-wasm-with-policy.ps1
#   powershell -File <path-to-this-script> fixtures/mini.phi.json

$ErrorActionPreference = 'Stop'

# Resolve project root from the script location, independent of current cwd.
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

$chart = if ($args.Count -ge 1) { $args[0] } else { 'fixtures/mini.phi.json' }
$wasm = '_build/wasm/debug/build/cmd/judge/judge.wasm'
$policy = Join-Path $root '.wasm-policy.tmp.json'

# Locate moonrun: PATH first, then standard MoonBit install locations.
$moonrun = $null
$found = Get-Command moonrun -ErrorAction SilentlyContinue
if ($found) { $moonrun = $found.Source }
if (-not $moonrun) {
    foreach ($candidate in @(
        (Join-Path $HOME '.moon/bin/moonrun.exe'),
        (Join-Path $HOME '.moon/bin/moonrun')
    )) {
        if (Test-Path $candidate) { $moonrun = $candidate; break }
    }
}
if (-not $moonrun) {
    throw 'moonrun not found. Install MoonBit or add moonrun to PATH.'
}

# Ensure the wasm artifact exists.
moon build --target wasm
if ($LASTEXITCODE -ne 0) { throw 'moon build --target wasm failed.' }

# fs.read roots are resolved relative to the policy file, which lives at the
# project root here, so "fixtures" maps to <project-root>/fixtures.
$policyJson = '{ "fs": { "read": ["fixtures"] } }'
[System.IO.File]::WriteAllText(
    $policy,
    $policyJson,
    (New-Object System.Text.UTF8Encoding($false))
)

try {
    Write-Host "runtime : $moonrun"
    Write-Host "module  : $wasm"
    Write-Host 'policy  : fs.read = [fixtures]'
    Write-Host "chart   : $chart"
    Write-Host '---'
    & $moonrun --policy $policy $wasm $chart
    if ($LASTEXITCODE -ne 0) {
        throw "moonrun exited with code $LASTEXITCODE"
    }
} finally {
    Remove-Item $policy -Force -ErrorAction SilentlyContinue
}
