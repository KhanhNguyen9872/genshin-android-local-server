<#
.SYNOPSIS
    Stops AstaPS and portable MongoDB 7.0 cleanly on Windows.
#>
[CmdletBinding()]
param(
    [string]$InstallDir = $PSScriptRoot
)

$ErrorActionPreference = "Continue"
$PidDir = Join-Path $InstallDir "pids"

function Stop-TrackedProcess {
    param([string]$PidFile, [string]$Name, [int]$GraceSeconds = 10)
    if (-not (Test-Path $PidFile)) { return }
    $pidVal = (Get-Content $PidFile -ErrorAction SilentlyContinue | Select-Object -First 1).Trim()
    if (-not $pidVal) { Remove-Item -Force $PidFile -ErrorAction SilentlyContinue; return }
    $proc = Get-Process -Id ([int]$pidVal) -ErrorAction SilentlyContinue
    if ($proc) {
        Write-Host "[INFO] Stopping $Name (PID $pidVal)..."
        try { $null = $proc.CloseMainWindow() } catch {}
        $waited = 0
        while (-not $proc.HasExited -and $waited -lt $GraceSeconds) {
            Start-Sleep -Seconds 1
            $waited++
        }
        if (-not $proc.HasExited) {
            Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
        }
        Write-Host "[OK]   $Name stopped." -ForegroundColor Green
    }
    Remove-Item -Force $PidFile -ErrorAction SilentlyContinue
}

Stop-TrackedProcess -PidFile (Join-Path $PidDir "astaps.pid") -Name "AstaPS" -GraceSeconds 15
Stop-TrackedProcess -PidFile (Join-Path $PidDir "mongod.pid") -Name "MongoDB 7.0" -GraceSeconds 15

Write-Host "[OK]   All local server processes stopped." -ForegroundColor Green
