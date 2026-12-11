param(
    [string]$BdsPath = $env:BDS,
    [string]$Version = '1.6.0',
    [string]$Config = 'Release'
)

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$pkgDir = Join-Path $repoRoot 'pkg'
$distDir = Join-Path $repoRoot "dist\$Version"
$packagesDir = Join-Path $distDir 'packages'

# Discover installed RAD Studio versions (or honor explicit -BdsPath / BDS env var)
$studioRoots = @('C:\Program Files (x86)\Embarcadero\Studio', 'C:\Program Files\Embarcadero\Studio')
$installedIdes = @()

if ($BdsPath) {
    if (Test-Path (Join-Path $BdsPath 'bin\rsvars.bat')) {
        $installedIdes += [PSCustomObject]@{ Version = (Split-Path -Leaf $BdsPath); Path = $BdsPath }
    }
} else {
    foreach ($root in $studioRoots) {
        if (-not (Test-Path $root)) { continue }
        Get-ChildItem $root -Directory | ForEach-Object {
            if (Test-Path (Join-Path $_.FullName 'bin\rsvars.bat')) {
                $installedIdes += [PSCustomObject]@{ Version = $_.Name; Path = $_.FullName }
            }
        }
    }
}

if (-not $installedIdes) {
    throw 'No RAD Studio / Delphi installation found. Set -BdsPath or the BDS environment variable.'
}

# Known package project mappings by BDS version folder name
$knownProjects = @{
    '15.0' = @{ Project = 'WakaTimePluginD7.dpk';    Platforms = @('Win32') }
    '23.0' = @{ Project = 'WakaTimePluginXE2.dproj'; Platforms = @('Win32') } # legacy mapping if needed
    '22.0' = @{ Project = 'WakaTimePlugin11_3.dproj'; Platforms = @('Win32') }
    '37.0' = @{ Project = 'WakaTimePlugin13_0.dproj'; Platforms = @('Win32', 'Win64') }
}
# Note: BDS 23.0 is Delphi 12.0 Athens (the repo's XE2 project targets BDS 9.0).
$knownProjects['23.0'] = @{ Project = 'WakaTimePlugin12_0.dproj'; Platforms = @('Win32') }

$builtAny = $false
foreach ($ide in $installedIdes) {
    $bdsVer = $ide.Version
    $bdsPath = $ide.Path

    if (-not $knownProjects.ContainsKey($bdsVer)) {
        Write-Host "Skipping BDS $bdsVer ($bdsPath): no matching package project defined yet." -ForegroundColor Yellow
        continue
    }

    $mapping = $knownProjects[$bdsVer]
    $projectFile = Join-Path $pkgDir $mapping.Project
    if (-not (Test-Path $projectFile)) { continue }

    $rsvars = Join-Path $bdsPath 'bin\rsvars.bat'
    $bplDir = Join-Path $env:PUBLIC "Documents\Embarcadero\Studio\$bdsVer\Bpl"
    $name = [System.IO.Path]::GetFileNameWithoutExtension($mapping.Project)

    foreach ($platform in $mapping.Platforms) {
        Write-Host "Building $name for RAD Studio $bdsVer ($Config|$platform)..." -ForegroundColor Cyan
        cmd /c "`"$rsvars`" && msbuild /t:Rebuild /p:Config=$Config /p:Platform=$platform `"$projectFile`" /v:m"
        if ($LASTEXITCODE -ne 0) { throw "Build failed for $name ($platform)" }

        $outSub = Join-Path $distDir "$name\$($platform.ToLower())"
        New-Item -ItemType Directory -Force -Path $outSub | Out-Null

        $bplName = "$name.bpl"
        $builtBpl = if ($platform -eq 'Win64') {
            Join-Path $bplDir "Win64\$bplName"
        } else {
            Join-Path $bplDir $bplName
        }

        if (-not (Test-Path $builtBpl)) {
            $localBpl = Join-Path $pkgDir "$platform\$Config\$bplName"
            if (Test-Path $localBpl) { $builtBpl = $localBpl }
        }

        if (-not (Test-Path $builtBpl)) {
            throw "Built BPL not found for $name ($platform)"
        }

        Copy-Item $builtBpl (Join-Path $outSub $bplName) -Force

        # Create a ready-to-install per-IDE zip package
        New-Item -ItemType Directory -Force -Path $packagesDir | Out-Null
        $zipName = "delphi-wakatime-$Version-radstudio$bdsVer-$($platform.ToLower()).zip"
        $zipPath = Join-Path $packagesDir $zipName
        if (Test-Path $zipPath) { Remove-Item $zipPath -Force }

        $stagingDir = Join-Path $env:TEMP ("wakatime-pkg-" + $name + "-" + $platform + "-" + $PID)
        New-Item -ItemType Directory -Force -Path $stagingDir | Out-Null
        try {
            Copy-Item (Join-Path $outSub $bplName) (Join-Path $stagingDir $bplName) -Force
            @"
WakaTime Plugin for RAD Studio / Delphi $Version
Target IDE: RAD Studio $bdsVer ($platform)

Installation:
1. Close RAD Studio if it is currently running.
2. Open RAD Studio, go to Component -> Install Packages... -> Add...
3. Select the $bplName file from this archive.
4. Go to Tools -> WakaTime Settings and enter your WakaTime API key.

Repository: https://github.com/wakatime/delphi-wakatime
License: BSD 3-Clause
"@ | Set-Content -Path (Join-Path $stagingDir 'README.txt') -Encoding ASCII

            Compress-Archive -Path (Join-Path $stagingDir '*') -DestinationPath $zipPath -Force
            Write-Host "Created $zipPath" -ForegroundColor Green
            $builtAny = $true
        } finally {
            Remove-Item -Recurse -Force $stagingDir -ErrorAction SilentlyContinue
        }
    }
}

if (-not $builtAny) {
    Write-Warning 'No compatible RAD Studio package was built on this machine.'
}

Write-Host "Packages built into $distDir" -ForegroundColor Green
