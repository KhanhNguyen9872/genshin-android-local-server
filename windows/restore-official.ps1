<#
.SYNOPSIS
    Emergency restore of your official Genshin Impact Windows Registry profile.
#>
[CmdletBinding()]
param(
    [string]$InstallDir = $PSScriptRoot
)

$ErrorActionPreference = "Stop"

$ProfileDir = Join-Path $InstallDir "profiles"
$StateFile = Join-Path $ProfileDir ".state"
$OfficialReg = Join-Path $ProfileDir "official.reg"
$RegKeyWin = "HKCU\Software\miHoYo\Genshin Impact"

if (Get-Process -Name "GenshinImpact" -ErrorAction SilentlyContinue) {
    throw "Close GenshinImpact.exe before restoring the Registry profile."
}

if (-not (Test-Path $OfficialReg)) {
    throw "No official backup found at $OfficialReg."
}

& reg.exe delete $RegKeyWin /f 2>$null | Out-Null
& reg.exe import $OfficialReg | Out-Null
Set-Content -Path $StateFile -Value "official"
Write-Host "[OK]   Official Registry profile restored from $OfficialReg." -ForegroundColor Green
