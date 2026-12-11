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

# Registry version subkeys under Borland\Delphi, CodeGear\BDS and Embarcadero\BDS:
#   5.0=D2007, 6.0=D2009, 7.0=D2010, 8.0=XE, 9.0=XE2, 10.0=XE3, 11.0=XE4, 12.0=XE5,
#   14.0=XE6, 15.0=XE7, 16.0=XE8, 17.0=D10.0, 18.0=D10.1, 19.0=D10.2, 20.0=D10.3,
#   21.0=D10.4, 22.0=D11, 23.0=D12, 37.0=D13
$bdsRegToCompiler = @{
    '5.0' = 18.5; '6.0' = 20.0; '7.0' = 21.0; '8.0' = 22.0; '9.0' = 23.0;
    '10.0' = 24.0; '11.0' = 25.0; '12.0' = 26.0; '14.0' = 27.0; '15.0' = 28.0; '16.0' = 29.0;
    '17.0' = 30.0; '18.0' = 31.0; '19.0' = 32.0; '20.0' = 33.0; '21.0' = 34.0;
    '22.0' = 35.0; '23.0' = 36.0; '37.0' = 37.0
}
$compilerToSlug = @{
    15.0 = 'delphi7'; 18.5 = 'delphi2007'; 20.0 = 'delphi2009'; 21.0 = 'delphi2010';
    22.0 = 'delphi-xe'; 23.0 = 'delphi-xe2'; 24.0 = 'delphi-xe3'; 25.0 = 'delphi-xe4';
    26.0 = 'delphi-xe5'; 27.0 = 'delphi-xe6'; 28.0 = 'delphi-xe7'; 29.0 = 'delphi-xe8';
    30.0 = 'delphi-10.0'; 31.0 = 'delphi-10.1'; 32.0 = 'delphi-10.2'; 33.0 = 'delphi-10.3';
    34.0 = 'delphi-10.4'; 35.0 = 'delphi-11.3'; 36.0 = 'delphi-12.0'; 37.0 = 'radstudio-13.0'
}
$compilerToProject = @{
    15.0 = 'WakaTimePluginD7.dpk'; 18.5 = 'WakaTimePlugin2007.dpk'; 20.0 = 'WakaTimePlugin2009.dpk';
    21.0 = 'WakaTimePlugin2010.dpk'; 22.0 = 'WakaTimePluginXE.dpk'; 23.0 = 'WakaTimePluginXE2';
    24.0 = 'WakaTimePluginXE3.dpk'; 25.0 = 'WakaTimePluginXE4.dpk'; 26.0 = 'WakaTimePluginXE5.dpk';
    27.0 = 'WakaTimePluginXE6.dpk'; 28.0 = 'WakaTimePluginXE7.dpk'; 29.0 = 'WakaTimePluginXE8.dpk';
    30.0 = 'WakaTimePlugin10.dproj'; 32.0 = 'WakaTimePlugin10_2.dproj';
    35.0 = 'WakaTimePlugin11_3.dproj'; 36.0 = 'WakaTimePlugin12_0.dproj'; 37.0 = 'WakaTimePlugin13_0.dproj'
}

# Discover installed IDEs
$discovered = @{}

if ($BdsPath) {
    $discovered[(Split-Path -Leaf $BdsPath)] = $BdsPath
} else {
    foreach ($root in @('C:\Program Files (x86)\Embarcadero\Studio', 'C:\Program Files\Embarcadero\Studio')) {
        if (Test-Path $root) {
            Get-ChildItem $root -Directory | Where-Object { Test-Path (Join-Path $_.FullName 'bin\dcc32.exe') } | ForEach-Object {
                $discovered[$_.Name] = $_.FullName
            }
        }
    }
    # Registry: Borland (D7), CodeGear (D2007-D2010), Embarcadero (XE-D13)
    $regPaths = @(
        'HKLM:\SOFTWARE\WOW6432Node\Borland\Delphi',
        'HKLM:\SOFTWARE\WOW6432Node\CodeGear\BDS',
        'HKLM:\SOFTWARE\WOW6432Node\Embarcadero\BDS'
    )
    foreach ($rp in $regPaths) {
        if (-not (Test-Path $rp)) { continue }
        Get-ChildItem $rp | ForEach-Object {
            $verKey = Split-Path -Leaf $_.PSChildName
            $rootDir = (Get-ItemProperty $_.PSPath -Name RootDir -ErrorAction SilentlyContinue).RootDir
            if ($rootDir -and (Test-Path (Join-Path $rootDir 'bin\dcc32.exe'))) {
                $compilerVer = if ($rp -like '*Embarcadero*' -or $rp -like '*CodeGear*') { $bdsRegToCompiler[$verKey] } else { 15.0 }
                if ($compilerVer) { $discovered[[string]$compilerVer] = $rootDir }
            }
        }
    }
    foreach ($legacyRoot in @('C:\Program Files (x86)\Borland\Delphi7', 'C:\Program Files\Borland\Delphi7')) {
        if ((Test-Path (Join-Path $legacyRoot 'bin\dcc32.exe')) -and (-not $discovered.ContainsKey('15.0'))) {
            $discovered['15.0'] = $legacyRoot
        }
    }
}

if (-not $discovered.Count) {
    throw 'No Delphi / RAD Studio installation found. Set -BdsPath or the BDS environment variable.'
}

function Resolve-ProjectPath([double]$CompilerVer) {
    $base = $compilerToProject[$CompilerVer]
    if (-not $base) { return $null }
    $dproj = Join-Path $pkgDir "$base.dproj"
    if (Test-Path $dproj) { return $dproj }
    $dpk = Join-Path $pkgDir "$base.dpk"
    if (Test-Path $dpk) { return $dpk }
    # Fallback to .dpk of same base name
    $dpk2 = Join-Path $pkgDir ($base -replace '\.dproj$', '.dpk')
    if (Test-Path $dpk2) { return $dpk2 }
    return $null
}

$builtAny = $false
$seenCompilers = @{}
foreach ($key in ($discovered.Keys | Sort-Object)) {
    $compilerVer = 0.0
    $bdsPath = $discovered[$key]
    if ($key -match '^\d+(\.\d+)?$' -and $compilerToSlug.ContainsKey([double]$key)) {
        $compilerVer = [double]$key
    } elseif ($bdsRegToCompiler.ContainsKey($key)) {
        $compilerVer = $bdsRegToCompiler[$key]
    } else {
        continue
    }

    if ($seenCompilers.ContainsKey($compilerVer)) { continue }
    $seenCompilers[$compilerVer] = $true

    $projectFile = Resolve-ProjectPath $compilerVer
    if (-not $projectFile) {
        Write-Host "Skipping Delphi $compilerVer ($bdsPath): no package project in pkg\." -ForegroundColor Yellow
        continue
    }

    $slug = $compilerToSlug[$compilerVer]
    $name = [System.IO.Path]::GetFileNameWithoutExtension($projectFile)
    $rsvars = Join-Path $bdsPath 'bin\rsvars.bat'
    if (-not (Test-Path $rsvars)) { $rsvars = $null }
    $bdsLib = if ($compilerVer -ge 20.0) { Join-Path $bdsPath 'lib\win32\release' } else { Join-Path $bdsPath 'lib' }
    $bplDir = Join-Path $env:PUBLIC "Documents\Embarcadero\Studio\$key\Bpl"
    if ($compilerVer -eq 15.0) { $bplDir = Join-Path $bdsPath 'Projects\Bpl' }

    foreach ($platform in @('Win32')) {
        if ($compilerVer -eq 37.0 -and (Test-Path (Join-Path $bdsPath 'bin64\dcc64.exe'))) {
            $platforms = @('Win32', 'Win64')
        } else {
            $platforms = @('Win32')
        }
        foreach ($platform in $platforms) {
            Write-Host "Building $name for Delphi $compilerVer ($Config|$platform)..." -ForegroundColor Cyan
            $tmpBuild = Join-Path $env:TEMP ("waka-build-$name-$platform-$PID")
            New-Item -ItemType Directory -Force -Path "$tmpBuild\bpl", "$tmpBuild\dcp", "$tmpBuild\dcu" | Out-Null

            Push-Location $pkgDir
            try {
                if ($projectFile.EndsWith('.dproj') -and $rsvars) {
                    cmd /c "`"$rsvars`" && msbuild /t:Rebuild /p:Config=$Config /p:Platform=$platform /p:DCC_BplOutput=`"$tmpBuild\bpl`" /p:DCC_DcpOutput=`"$tmpBuild\dcp`" `"$projectFile`" /v:m"
                    if ($LASTEXITCODE -ne 0) { throw "MSBuild failed for $name ($platform)" }
                } else {
                    $dcc = Join-Path $bdsPath 'bin\dcc32.exe'
                    $targetLib = $bdsLib
                    if ($platform -eq 'Win64' -and (Test-Path (Join-Path $bdsPath 'bin64\dcc64.exe'))) {
                        $dcc = Join-Path $bdsPath 'bin64\dcc64.exe'
                        $targetLib = Join-Path $bdsPath 'lib\win64\release'
                    }
                    $resFile = Join-Path $pkgDir "$name.res"
                    $createdRes = $false
                    if (-not (Test-Path $resFile)) {
                        Set-Content "$tmpBuild\empty.rc" '' -Encoding ASCII
                        & brcc32 -fo"$resFile" "$tmpBuild\empty.rc" | Out-Null
                        $createdRes = $true
                    }
                    try {
                        $nsFlag = if ($compilerVer -ge 20.0) { '-NSSystem;Winapi;Vcl;Xml;Data' } else { '' }
                        cmd /c "`"$dcc`" -B -O+ -Q $nsFlag -R`".`" -I`"..\src`" -U`"$targetLib;..\src`" -LUdesignide -LE`"$tmpBuild\bpl`" -LN`"$tmpBuild\dcp`" -N`"$tmpBuild\dcu`" `"$name.dpk`""
                        if ($LASTEXITCODE -ne 0) { throw "$dcc failed for $name ($platform)" }
                    } finally {
                        if ($createdRes -and (Test-Path $resFile)) { Remove-Item $resFile -Force }
                    }
                }
            } finally {
                Pop-Location
            }

            $outSub = Join-Path $distDir "$name\$($platform.ToLower())"
            New-Item -ItemType Directory -Force -Path $outSub | Out-Null
            $bplName = "$name.bpl"

            $builtBpl = Join-Path $tmpBuild "bpl\$bplName"
            if (-not (Test-Path $builtBpl)) {
                $candidates = @(
                    (Join-Path $bplDir $(if ($platform -eq 'Win64') { "Win64\$bplName" } else { $bplName })),
                    (Join-Path $pkgDir "$platform\$Config\$bplName")
                )
                foreach ($c in $candidates) { if (Test-Path $c) { $builtBpl = $c; break } }
            }
            if (-not (Test-Path $builtBpl)) { throw "Built BPL not found for $name ($platform)" }

            Copy-Item $builtBpl (Join-Path $outSub $bplName) -Force

            New-Item -ItemType Directory -Force -Path $packagesDir | Out-Null
            $zipName = "delphi-wakatime-$Version-$slug-$($platform.ToLower()).zip"
            $zipPath = Join-Path $packagesDir $zipName
            if (Test-Path $zipPath) { Remove-Item $zipPath -Force }

            $stagingDir = Join-Path $tmpBuild 'staging'
            New-Item -ItemType Directory -Force -Path $stagingDir | Out-Null
            Copy-Item (Join-Path $outSub $bplName) (Join-Path $stagingDir $bplName) -Force
            @"
WakaTime Plugin for Delphi / RAD Studio $Version
Target IDE: $slug ($platform)

Installation:
1. Close the IDE if it is currently running.
2. Open the IDE, go to Component -> Install Packages... -> Add...
3. Select the $bplName file from this archive.
4. Go to Tools -> WakaTime Settings and enter your WakaTime API key.

Repository: https://github.com/wakatime/delphi-wakatime
License: BSD 3-Clause
"@ | Set-Content -Path (Join-Path $stagingDir 'README.txt') -Encoding ASCII

            Compress-Archive -Path (Join-Path $stagingDir '*') -DestinationPath $zipPath -Force
            Write-Host "Created $zipPath" -ForegroundColor Green
            Remove-Item -Recurse -Force $tmpBuild -ErrorAction SilentlyContinue
            $builtAny = $true
        }
    }
}

if (-not $builtAny) { Write-Warning 'No compatible Delphi package was built on this machine.' }
Write-Host "Packages built into $distDir" -ForegroundColor Green
