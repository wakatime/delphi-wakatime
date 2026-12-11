param(
    [string]$BdsPath = $env:BDS
)

$ErrorActionPreference = 'Stop'

if (-not $BdsPath) {
    $BdsPath = @(
        'C:\Program Files (x86)\Embarcadero\Studio\37.0',
        'C:\Program Files\Embarcadero\Studio\37.0',
        'C:\Program Files (x86)\Embarcadero\Studio\23.0'
    ) | Where-Object { Test-Path (Join-Path $_ 'bin\rsvars.bat') } | Select-Object -First 1
}

if (-not $BdsPath) { throw 'RAD Studio not found' }

$outDir = Join-Path $PSScriptRoot 'bin\e2e'
New-Item -ItemType Directory -Force -Path $outDir | Out-Null
$rtlRelease = Join-Path $BdsPath 'lib\win32\release'
$rsvars = Join-Path $BdsPath 'bin\rsvars.bat'
$driverDpr = Join-Path $PSScriptRoot 'E2EDriver.dpr'

Write-Host "Compiling E2E driver..." -ForegroundColor Cyan
cmd /c "`"$rsvars`" && dcc32 -B -Q -LUdesignide -NSSystem;Winapi -U`"$rtlRelease;$PSScriptRoot\..\src`" -E`"$outDir`" -N`"$outDir`" `"$driverDpr`""
if ($LASTEXITCODE -ne 0) { throw "E2E driver compilation failed ($LASTEXITCODE)" }

# Find a free localhost TCP port
$listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, 0)
$listener.Start()
$port = ([System.Net.IPEndPoint]$listener.LocalEndpoint).Port
$listener.Stop()

$captureFile = Join-Path $outDir 'captured-requests.jsonl'
$serverScript = Join-Path $outDir 'mock-server.ps1'
if (Test-Path $captureFile) { Remove-Item $captureFile }

# Write a standalone raw TCP HTTP/1.1 mock server script
@'
param($Port, $CaptureFile)
$tcp = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, $Port)
$tcp.Start()
$endTime = (Get-Date).AddSeconds(90)
while ((Get-Date) -lt $endTime) {
    $client = $tcp.AcceptTcpClient()
    try {
        $stream = $client.GetStream()
        $stream.ReadTimeout = 3000
        $buffer = New-Object byte[] 65536
        $requestText = ''
        while ($true) {
            $read = $stream.Read($buffer, 0, $buffer.Length)
            if ($read -le 0) { break }
            $requestText += [System.Text.Encoding]::UTF8.GetString($buffer, 0, $read)
            $headerEnd = $requestText.IndexOf("`r`n`r`n")
            if ($headerEnd -ge 0) {
                $headers = $requestText.Substring(0, $headerEnd)
                $contentLength = 0
                if ($headers -match '(?im)^Content-Length:\s*(\d+)') { $contentLength = [int]$Matches[1] }
                $bodySoFar = $requestText.Substring($headerEnd + 4)
                if ([System.Text.Encoding]::UTF8.GetByteCount($bodySoFar) -ge $contentLength) { break }
            }
        }
        $headerEnd = $requestText.IndexOf("`r`n`r`n")
        if ($headerEnd -gt 0) {
            $headers = $requestText.Substring(0, $headerEnd)
            $body = $requestText.Substring($headerEnd + 4)
            $reqLines = $headers -split "`r`n"
            $method, $url = $reqLines[0].Split(' ')[0..1]
            $ua = ''
            foreach ($line in $reqLines) {
                if ($line -match '(?i)^User-Agent:\s*(.+)$') { $ua = $Matches[1].Trim() }
            }
            $entry = @{ method = $method; url = $url; userAgent = $ua; body = $body } | ConvertTo-Json -Compress
            try {
                [System.IO.File]::AppendAllText($CaptureFile, $entry + "`r`n", [System.Text.Encoding]::UTF8)
            } catch {
                [System.IO.File]::AppendAllText("$CaptureFile.err", $_.Exception.ToString() + "`r`n")
            }
        }
        $respBody = '{"data":[{"id":"e2e-hb-1"}]}'
        $statusCode = '202 Accepted'
        if ($url -match 'statusbar/today') {
            $respBody = '{"data":{"grand_total":{"text":"1 hr 23 mins","hours":1,"minutes":23,"total_seconds":4980},"categories":[{"name":"coding","text":"1 hr 23 mins","hours":1}]}}'
            $statusCode = '200 OK'
        }
        $respBytes = [System.Text.Encoding]::UTF8.GetBytes($respBody)
        $respHeader = "HTTP/1.1 $statusCode`r`nContent-Type: application/json`r`nContent-Length: $($respBytes.Length)`r`nConnection: close`r`n`r`n"
        $respHeaderBytes = [System.Text.Encoding]::ASCII.GetBytes($respHeader)
        $stream.Write($respHeaderBytes, 0, $respHeaderBytes.Length)
        $stream.Write($respBytes, 0, $respBytes.Length)
        $stream.Flush()
    } catch {} finally {
        $client.Close()
    }
}
$tcp.Stop()
'@ | Set-Content -Path $serverScript -Encoding UTF8

$serverArgs = "-NoProfile -ExecutionPolicy Bypass -File `"$serverScript`" $port `"$captureFile`""
$serverProc = Start-Process -FilePath 'powershell.exe' -ArgumentList $serverArgs -PassThru -WindowStyle Hidden -RedirectStandardError (Join-Path $outDir 'server-err.log') -RedirectStandardOutput (Join-Path $outDir 'server-out.log')

$tempHome = Join-Path $env:TEMP ("wakatime-e2e-home-" + $PID)
New-Item -ItemType Directory -Force -Path $tempHome | Out-Null

try {
    Start-Sleep -Milliseconds 600
    if ($serverProc.HasExited) { throw "Mock server exited prematurely with code $($serverProc.ExitCode)" }
    Write-Host "Mock server PID=$($serverProc.Id) listening on $port"
    Write-Host "Running E2E driver against http://127.0.0.1:$port/api/v1 ..." -ForegroundColor Cyan
    & (Join-Path $outDir 'E2EDriver.exe') $tempHome "http://127.0.0.1:$port/api/v1"
    if ($LASTEXITCODE -ne 0) { throw "E2E driver failed ($LASTEXITCODE)" }

    # Wait up to 30s for both heartbeats to arrive (WPAD/cold-start can take several seconds)
    $deadline = (Get-Date).AddSeconds(30)
    while ((Get-Date) -lt $deadline) {
        if ((Test-Path $captureFile) -and ((Get-Content $captureFile -Raw) -match 'Main\.cpp')) { break }
        Start-Sleep -Milliseconds 500
    }

    if (-not (Test-Path $captureFile)) {
        Write-Host "--- Plugin log ---" -ForegroundColor Yellow
        Get-Content (Join-Path $tempHome '.wakatime\wakatime-d13_0.log') -ErrorAction SilentlyContinue
        Write-Host "--- CLI log ---" -ForegroundColor Yellow
        Get-Content (Join-Path $tempHome 'wakatime.log') -ErrorAction SilentlyContinue | Select-Object -Last 15
        Write-Host "--- CLI internal cfg ---" -ForegroundColor Yellow
        Get-Content (Join-Path $tempHome 'wakatime-internal.cfg') -ErrorAction SilentlyContinue
        Write-Host "Preserved temp home for debugging: $tempHome" -ForegroundColor Yellow
        throw 'Mock server captured no requests from wakatime-cli'
    }

    $requests = Get-Content $captureFile -Encoding UTF8 | ForEach-Object { $_ | ConvertFrom-Json }
    $heartbeats = $requests | Where-Object { $_.method -eq 'POST' -and $_.body -match 'Unit1\.pas|Main\.cpp' }

    $delphiHb = $heartbeats | Where-Object { $_.body -match 'Unit1\.pas' -and $_.body -notmatch '"category"' } | Select-Object -First 1
    $buildHb = $heartbeats | Where-Object { $_.body -match '"category":"building"' } | Select-Object -First 1
    $cppHb = $heartbeats | Where-Object { $_.body -match 'Main\.cpp' } | Select-Object -First 1

    if (-not $delphiHb) { throw 'Delphi heartbeat missing' }
    if (-not $buildHb) { throw 'Build heartbeat missing' }
    if (-not $cppHb) { throw 'C++Builder heartbeat missing' }

    if ($delphiHb.userAgent -notmatch 'delphi-wakatime/1\.6\.0') { throw "Unexpected Delphi UA: $($delphiHb.userAgent)" }
    if ($cppHb.userAgent -notmatch 'cppbuilder-wakatime/1\.6\.0') { throw "Unexpected C++Builder UA: $($cppHb.userAgent)" }

    $d0 = @($delphiHb.body | ConvertFrom-Json)[0]
    $b0 = @($buildHb.body | ConvertFrom-Json)[0]
    $c0 = @($cppHb.body | ConvertFrom-Json)[0]

    $dEntity = $d0.entity -replace '/', '\'
    $cEntity = $c0.entity -replace '/', '\'
    if ($dEntity -notlike '*My Project=v1\Unit1.pas') { throw "Delphi entity corrupted: $($d0.entity)" }
    if ($d0.lines -ne 42) { throw "Expected 42 lines, got $($d0.lines)" }
    if ($d0.is_write -eq $true) { throw 'Typing/focus heartbeat must have is_write=false' }

    if ($b0.category -ne 'building') { throw "Expected building category, got $($b0.category)" }
    if ($b0.lineno -ne 15) { throw "Expected lineno=15, got $($b0.lineno)" }
    if ($b0.cursorpos -ne 8) { throw "Expected cursorpos=8, got $($b0.cursorpos)" }

    if ($cEntity -notlike '*My Project=v1\Main.cpp') { throw "Cpp entity corrupted: $($c0.entity)" }
    if ($c0.is_write -ne $true) { throw 'Save heartbeat must have is_write=true' }

    Write-Host "E2E PASSED: wakatime-cli installed and delivered Delphi + C++Builder heartbeats correctly!" -ForegroundColor Green
}
finally {
    if ($serverProc -and -not $serverProc.HasExited) {
        Stop-Process -Id $serverProc.Id -Force -ErrorAction SilentlyContinue
    }
    if ($?) {
        Remove-Item -Recurse -Force $tempHome -ErrorAction SilentlyContinue
    }
}
