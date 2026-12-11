param(
    [string]$BdsPath = $env:BDS
)

$ErrorActionPreference = 'Stop'

if (-not $BdsPath) {
    $candidates = @(
        'C:\Program Files (x86)\Embarcadero\Studio\37.0',
        'C:\Program Files\Embarcadero\Studio\37.0',
        'C:\Program Files (x86)\Embarcadero\Studio\23.0',
        'C:\Program Files (x86)\Embarcadero\Studio\22.0'
    )
    $BdsPath = $candidates | Where-Object { Test-Path (Join-Path $_ 'bin\rsvars.bat') } | Select-Object -First 1
}

if (-not $BdsPath -or -not (Test-Path (Join-Path $BdsPath 'bin\rsvars.bat'))) {
    throw 'RAD Studio / Delphi installation not found. Set -BdsPath or the BDS environment variable.'
}

$repoRoot = Split-Path -Parent $PSScriptRoot
$outDir = Join-Path $PSScriptRoot 'bin'
New-Item -ItemType Directory -Force -Path $outDir | Out-Null

$dunitSrc = Join-Path $BdsPath 'source\DUnit\src'
$rtlRelease = Join-Path $BdsPath 'lib\win32\release'
$rsvars = Join-Path $BdsPath 'bin\rsvars.bat'

$cmd = "`"$rsvars`" && dcc32 -B -Q -LUdesignide -NSSystem;Winapi;Vcl -U`"$rtlRelease;$repoRoot\src;$dunitSrc;$PSScriptRoot`" -E`"$outDir`" -N`"$outDir`" `"$PSScriptRoot\WakaTimeTestRunner.dpr`" && `"$outDir\WakaTimeTestRunner.exe`" -h"

Write-Host "Running DUnit tests using RAD Studio at $BdsPath..." -ForegroundColor Cyan
cmd /c $cmd
if ($LASTEXITCODE -ne 0) {
    Write-Host "Tests FAILED (exit code $LASTEXITCODE)" -ForegroundColor Red
    exit $LASTEXITCODE
}
Write-Host "All unit tests PASSED" -ForegroundColor Green
