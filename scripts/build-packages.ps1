param(
    [string]$BdsPath = $env:BDS,
    [string]$Version = '1.6.0',
    [string]$Config = 'Release'
)

$ErrorActionPreference = 'Stop'

if (-not $BdsPath) {
    $BdsPath = @(
        'C:\Program Files (x86)\Embarcadero\Studio\37.0',
        'C:\Program Files\Embarcadero\Studio\37.0',
        'C:\Program Files (x86)\Embarcadero\Studio\23.0',
        'C:\Program Files (x86)\Embarcadero\Studio\22.0'
    ) | Where-Object { Test-Path (Join-Path $_ 'bin\rsvars.bat') } | Select-Object -First 1
}

if (-not $BdsPath) { throw 'RAD Studio installation not found. Set -BdsPath or BDS environment variable.' }

$bdsVersion = Split-Path -Leaf $BdsPath
$commonDir = Join-Path $env:PUBLIC "Documents\Embarcadero\Studio\$bdsVersion"
$bplDir = Join-Path $commonDir 'Bpl'
$rsvars = Join-Path $BdsPath 'bin\rsvars.bat'
$pkgDir = Join-Path (Split-Path -Parent $PSScriptRoot) 'pkg'
$distDir = Join-Path (Split-Path -Parent $PSScriptRoot) "dist\$Version"

# Map package projects to the RAD Studio BDS version they target
$targets = @(
    @{ Project = 'WakaTimePlugin11_3.dproj'; Platforms = @('Win32'); BdsDir = '22.0' },
    @{ Project = 'WakaTimePlugin12_0.dproj'; Platforms = @('Win32'); BdsDir = '23.0' },
    @{ Project = 'WakaTimePlugin13_0.dproj'; Platforms = @('Win32', 'Win64'); BdsDir = '37.0' }
)

foreach ($target in $targets) {
    $dproj = Join-Path $pkgDir $target.Project
    if (-not (Test-Path $dproj)) { continue }
    $name = [System.IO.Path]::GetFileNameWithoutExtension($target.Project)

    foreach ($platform in $target.Platforms) {
        Write-Host "Building $name ($Config|$platform)..." -ForegroundColor Cyan
        cmd /c "`"$rsvars`" && msbuild /t:Rebuild /p:Config=$Config /p:Platform=$platform `"$dproj`" /v:m"
        if ($LASTEXITCODE -ne 0) { throw "Build failed for $name ($platform)" }

        $outSub = Join-Path $distDir "$name\$($platform.ToLower())"
        New-Item -ItemType Directory -Force -Path $outSub | Out-Null

        $bplName = "$name.bpl"
        $builtBpl = if ($platform -eq 'Win64') {
            Join-Path $bplDir "Win64\$bplName"
        } else {
            Join-Path $bplDir $bplName
        }

        if (Test-Path $builtBpl) {
            Copy-Item $builtBpl (Join-Path $outSub $bplName) -Force
        } else {
            # Fallback to local project output if a different common dir was used
            $localBpl = Join-Path $pkgDir "$platform\$Config\$bplName"
            if (Test-Path $localBpl) {
                Copy-Item $localBpl (Join-Path $outSub $bplName) -Force
            } else {
                Write-Warning "Built BPL not found at $builtBpl or $localBpl"
            }
        }
    }
}

Write-Host "Packages built into $distDir" -ForegroundColor Green
