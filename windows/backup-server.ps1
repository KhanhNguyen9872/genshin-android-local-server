<#
.SYNOPSIS
    Creates a cold backup ZIP of MongoDB save data and AstaPS configuration on Windows.
#>
[CmdletBinding()]
param(
    [string]$InstallDir = $PSScriptRoot
)

$ErrorActionPreference = "Stop"

$StopScript = Join-Path $InstallDir "stop-server.ps1"
if (Test-Path $StopScript) {
    & $StopScript -InstallDir $InstallDir
}

$Stamp = Get-Date -Format "yyyyMMdd-HHmmss"
$BackupDir = Join-Path $InstallDir "backups"
$StageDir = Join-Path $BackupDir "_stage_$Stamp"
$OutZip = Join-Path $BackupDir "genshin-local-backup-$Stamp.zip"

New-Item -ItemType Directory -Force -Path $BackupDir, $StageDir | Out-Null

try {
    $mongoData = Join-Path $InstallDir "mongodb-data"
    if (-not (Test-Path $mongoData)) { throw "mongodb-data not found at $mongoData." }
    Copy-Item -Recurse -Force $mongoData (Join-Path $StageDir "mongodb-data")

    $cfg = Join-Path $InstallDir "astaps\config.json"
    if (Test-Path $cfg) { Copy-Item -Force $cfg (Join-Path $StageDir "config.json") }

    $profiles = Join-Path $InstallDir "profiles"
    if (Test-Path $profiles) { Copy-Item -Recurse -Force $profiles (Join-Path $StageDir "profiles") }

    Compress-Archive -Path (Join-Path $StageDir "*") -DestinationPath $OutZip -Force
    Write-Host "[OK]   Backup created: $OutZip" -ForegroundColor Green
} finally {
    Remove-Item -Recurse -Force $StageDir -ErrorAction SilentlyContinue
}
