<#
.SYNOPSIS
    Starts portable MongoDB 7.0 and AstaPS on Windows (127.0.0.1:8088 / UDP :22101).
#>
[CmdletBinding()]
param(
    [string]$InstallDir = $PSScriptRoot,
    [string]$MaxHeap = "4096m"
)

$ErrorActionPreference = "Stop"

$JavaExe = Join-Path $InstallDir "runtime\jdk21\bin\java.exe"
$MongodExe = Join-Path $InstallDir "runtime\mongodb\bin\mongod.exe"
$MongoData = Join-Path $InstallDir "mongodb-data"
$MongoLog = Join-Path $InstallDir "mongodb.log"
$ServerDir = Join-Path $InstallDir "astaps"
$PidDir = Join-Path $InstallDir "pids"

if (-not (Test-Path $JavaExe))   { throw "JDK 21 not found at $JavaExe. Run windows\install.ps1 first." }
if (-not (Test-Path $MongodExe)) { throw "MongoDB 7.0 not found at $MongodExe. Run windows\install.ps1 first." }
New-Item -ItemType Directory -Force -Path $MongoData, $PidDir, (Join-Path $ServerDir "logs") | Out-Null

function Test-LocalPort([int]$Port) {
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        $iar = $client.BeginConnect("127.0.0.1", $Port, $null, $null)
        $ok = $iar.AsyncWaitHandle.WaitOne(300, $false)
        if ($ok -and $client.Connected) { $client.EndConnect($iar); return $true }
        return $false
    } catch {
        return $false
    } finally {
        $client.Close()
    }
}

# 1. Start MongoDB 7.0
if (-not (Test-LocalPort 27017)) {
    Write-Host "[INFO] Starting portable MongoDB 7.0 on 127.0.0.1:27017..."
    $mongoProc = Start-Process -FilePath $MongodExe `
        -ArgumentList "--dbpath `"$MongoData`" --bind_ip 127.0.0.1 --port 27017 --wiredTigerCacheSizeGB 0.5 --logpath `"$MongoLog`"" `
        -WindowStyle Hidden -PassThru
    Set-Content -Path (Join-Path $PidDir "mongod.pid") -Value $mongoProc.Id
    $ready = $false
    for ($i = 1; $i -le 30; $i++) {
        Start-Sleep -Seconds 1
        if (Test-LocalPort 27017) { $ready = $true; break }
    }
    if (-not $ready) { throw "MongoDB failed to start on 127.0.0.1:27017. Check $MongoLog" }
    Write-Host "[OK]   MongoDB 7.0 listening on 127.0.0.1:27017 (PID $($mongoProc.Id))" -ForegroundColor Green
} else {
    Write-Host "[OK]   MongoDB already listening on 127.0.0.1:27017" -ForegroundColor Green
}

# 2. Start AstaPS in its own interactive console window (for live GM commands)
if (Test-LocalPort 8088) {
    Write-Host "[OK]   AstaPS already listening on 127.0.0.1:8088" -ForegroundColor Green
    exit 0
}

Write-Host "[INFO] Starting AstaPS console window (HTTP :8088 / UDP :22101)..."
$javaArgs = "-Xms512m -Xmx$MaxHeap -cp `"patch_out;grasscutter.jar`" emu.grasscutter.Grasscutter"
$javaProc = Start-Process -FilePath $JavaExe -ArgumentList $javaArgs -WorkingDirectory $ServerDir -PassThru
Set-Content -Path (Join-Path $PidDir "astaps.pid") -Value $javaProc.Id

Write-Host "[INFO] Waiting for AstaPS to finish loading resources..."
for ($i = 1; $i -le 90; $i++) {
    Start-Sleep -Seconds 1
    if ($javaProc.HasExited) {
        throw "AstaPS exited unexpectedly with code $($javaProc.ExitCode)."
    }
    if (Test-LocalPort 8088) {
        $ver = "unknown"
        try {
            $status = Invoke-RestMethod -Uri "http://127.0.0.1:8088/status/server" -TimeoutSec 2 -UseBasicParsing
            if ($status.status.version) { $ver = $status.status.version }
        } catch {}
        Write-Host "[OK]   AstaPS ready! Version=$ver | HTTP http://127.0.0.1:8088 | UDP 127.0.0.1:22101 (t+${i}s)" -ForegroundColor Green
        exit 0
    }
}

throw "Timed out waiting for AstaPS on 127.0.0.1:8088."
