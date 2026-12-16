<#
.SYNOPSIS
    Launches the separate local Genshin Impact client with crash-safe Windows Registry isolation.
.DESCRIPTION
    Protects your official account login session stored in HKCU\Software\miHoYo\Genshin Impact:
      1. Refuses to run if GenshinImpact.exe or HoYoPlay (HYP.exe) is already running.
      2. Saves official registry keys to profiles\official.reg (only when state is 'official').
      3. Clears MIHOYOSDK_* login tokens (or restores profiles\local.reg) before starting the local copy.
      4. Waits for the local client to exit, saves profiles\local.reg, and restores profiles\official.reg.
#>
[CmdletBinding()]
param(
    [string]$GameDir = "",
    [string]$InstallDir = $PSScriptRoot
)

$ErrorActionPreference = "Stop"

$ConfigFile = Join-Path $InstallDir "client.json"
$ProfileDir = Join-Path $InstallDir "profiles"
$StateFile = Join-Path $ProfileDir ".state"
$OfficialReg = Join-Path $ProfileDir "official.reg"
$LocalReg = Join-Path $ProfileDir "local.reg"
$RegKeyWin = "HKCU\Software\miHoYo\Genshin Impact"
$RegKeyPs  = "HKCU:\Software\miHoYo\Genshin Impact"

New-Item -ItemType Directory -Force -Path $ProfileDir | Out-Null

# Resolve GameDir from parameter or saved client.json
if (-not $GameDir -and (Test-Path $ConfigFile)) {
    $saved = Get-Content $ConfigFile -Raw | ConvertFrom-Json
    $GameDir = $saved.gameDir
}
if (-not $GameDir) {
    throw "Specify -GameDir pointing to your separate local Genshin Impact copy (e.g. -GameDir `"D:\Games\GenshinImpact_Local`")."
}

$GameExe = Join-Path $GameDir "GenshinImpact.exe"
if (-not (Test-Path $GameExe)) {
    throw "GenshinImpact.exe not found in: $GameDir"
}

# Persist GameDir for future launches
@{ gameDir = $GameDir } | ConvertTo-Json | Set-Content -Path $ConfigFile

# Safety check: refuse if official client or HoYoPlay is running
foreach ($procName in @("GenshinImpact", "HYP", "HYPHelper")) {
    if (Get-Process -Name $procName -ErrorAction SilentlyContinue) {
        throw "Process '$procName' is currently running. Close the official game and HoYoPlay completely before launching the local client."
    }
}

# Verify local server is listening on 127.0.0.1:8088
$tcp = New-Object System.Net.Sockets.TcpClient
try {
    $iar = $tcp.BeginConnect("127.0.0.1", 8088, $null, $null)
    if (-not ($iar.AsyncWaitHandle.WaitOne(500, $false) -and $tcp.Connected)) {
        throw "Local server is not running on 127.0.0.1:8088. Run start-server.ps1 first."
    }
} finally {
    $tcp.Close()
}

# Verify patched Astrolabe.dll exists in local copy
$rootDll = Join-Path $GameDir "Astrolabe.dll"
$plugDll = Join-Path $GameDir "GenshinImpact_Data\Plugins\Astrolabe.dll"
if (-not (Test-Path $rootDll) -and -not (Test-Path $plugDll)) {
    Write-Host "[WARN] Astrolabe.dll not detected in $GameDir. Make sure hk4e-patch-universal is installed in your local copy." -ForegroundColor Yellow
}

$currentState = if (Test-Path $StateFile) { (Get-Content $StateFile -Raw).Trim() } else { "official" }

# Save official registry ONLY if state is 'official' (prevents overwriting backup after a crash)
if ($currentState -eq "official") {
    if (Test-Path $RegKeyPs) {
        Write-Host "[INFO] Backing up official Registry profile -> $OfficialReg"
        & reg.exe export $RegKeyWin $OfficialReg /y | Out-Null
    }
    Set-Content -Path $StateFile -Value "local"
} else {
    Write-Host "[WARN] Previous local session did not restore cleanly; preserving existing official.reg." -ForegroundColor Yellow
}

# Load local profile or scrub MIHOYOSDK_* login tokens so official tokens never touch local server
if (Test-Path $LocalReg) {
    Write-Host "[INFO] Loading saved local Registry profile..."
    & reg.exe delete $RegKeyWin /f 2>$null | Out-Null
    & reg.exe import $LocalReg | Out-Null
} elseif (Test-Path $RegKeyPs) {
    Write-Host "[INFO] Scrubbing official MIHOYOSDK_* login tokens for isolated local session..."
    $props = (Get-ItemProperty -Path $RegKeyPs).PSObject.Properties | Where-Object { $_.Name -like "MIHOYOSDK_*" }
    foreach ($p in $props) {
        Remove-ItemProperty -Path $RegKeyPs -Name $p.Name -ErrorAction SilentlyContinue
    }
}

Write-Host "[INFO] Launching isolated local client: $GameExe" -ForegroundColor Green
try {
    $proc = Start-Process -FilePath $GameExe -WorkingDirectory $GameDir -PassThru
    $proc.WaitForExit()
} finally {
    Write-Host "[INFO] Local client exited. Saving local profile and restoring official Registry..."
    if (Test-Path $RegKeyPs) {
        & reg.exe export $RegKeyWin $LocalReg /y | Out-Null
    }
    if (Test-Path $OfficialReg) {
        & reg.exe delete $RegKeyWin /f 2>$null | Out-Null
        & reg.exe import $OfficialReg | Out-Null
        Write-Host "[OK]   Official Registry profile restored cleanly." -ForegroundColor Green
    }
    Set-Content -Path $StateFile -Value "official"
}
