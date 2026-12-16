<#
.SYNOPSIS
    Portable Windows installer for Genshin Impact Local Server (AstaPS / Grasscutter).
.DESCRIPTION
    Provisions a self-contained runtime inside -InstallDir (default: C:\GenshinLocalServer):
      - Portable Adoptium Temurin JDK 21 (x64)
      - Portable MongoDB 7.0 Community Server (x64, no Windows Service installed)
      - Latest AstaPS grasscutter.jar + matching AstaPS-Resource pack
      - Runtime classpath patches (KCP-safe PacketPlayerStoreNotify + Statue quest 303 fix)
      - Helper scripts (start-server.ps1, stop-server.ps1, play-local.ps1, restore-official.ps1, backup-server.ps1)
#>
[CmdletBinding()]
param(
    [string]$InstallDir = "C:\GenshinLocalServer",
    [string]$JarPath = "",
    [string]$JarUrl = "",
    [string]$ResourcesZip = "",
    [string]$ResourcesUrl = "https://github.com/MeChen618/AstaPS-Resource/archive/refs/heads/main.zip",
    [switch]$ForceUpdate
)

$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

function Write-Info($msg) { Write-Host "[INFO] $msg" }
function Write-Ok($msg)   { Write-Host "[OK]   $msg" -ForegroundColor Green }
function Write-Warn($msg) { Write-Host "[WARN] $msg" -ForegroundColor Yellow }

if ([Environment]::Is64BitOperatingSystem -eq $false) {
    throw "64-bit Windows (x64) is required."
}

$RepoRoot = Split-Path -Parent $PSScriptRoot
$RuntimeDir = Join-Path $InstallDir "runtime"
$JdkDir = Join-Path $RuntimeDir "jdk21"
$MongoDir = Join-Path $RuntimeDir "mongodb"
$MongoDataDir = Join-Path $InstallDir "mongodb-data"
$ServerDir = Join-Path $InstallDir "astaps"
$TempDir = Join-Path $InstallDir "_tmp"

New-Item -ItemType Directory -Force -Path $RuntimeDir, $MongoDataDir, $ServerDir, (Join-Path $ServerDir "logs"), $TempDir | Out-Null

function Invoke-DownloadFile {
    param([string]$Url, [string]$OutFile)
    $tmp = "$OutFile.part"
    if (Test-Path $tmp) { Remove-Item -Force $tmp }
    if (Get-Command curl.exe -ErrorAction SilentlyContinue) {
        & curl.exe -fL --retry 3 -o $tmp $Url
        if ($LASTEXITCODE -ne 0) { throw "Download failed ($LASTEXITCODE): $Url" }
    } else {
        Invoke-WebRequest -Uri $Url -OutFile $tmp -UseBasicParsing
    }
    Move-Item -Force $tmp $OutFile
}

# Step 1: Portable Temurin JDK 21
Write-Info "Step 1/6: Checking portable Adoptium Temurin JDK 21..."
$JavaExe = Join-Path $JdkDir "bin\java.exe"
$JavacExe = Join-Path $JdkDir "bin\javac.exe"
$JarExe = Join-Path $JdkDir "bin\jar.exe"
if (-not (Test-Path $JavaExe)) {
    $jdkZip = Join-Path $TempDir "temurin-jdk21.zip"
    $jdkExtract = Join-Path $TempDir "jdk_extract"
    $jdkUrl = "https://api.adoptium.net/v3/binary/latest/21/ga/windows/x64/jdk/hotspot/normal/eclipse"
    Write-Info "Downloading Temurin JDK 21 (x64)..."
    Invoke-DownloadFile -Url $jdkUrl -OutFile $jdkZip
    if (Test-Path $jdkExtract) { Remove-Item -Recurse -Force $jdkExtract }
    Expand-Archive -Path $jdkZip -DestinationPath $jdkExtract -Force
    $inner = Get-ChildItem -Path $jdkExtract -Directory | Select-Object -First 1
    if (Test-Path $JdkDir) { Remove-Item -Recurse -Force $JdkDir }
    Move-Item -Path $inner.FullName -Destination $JdkDir
    Remove-Item -Recurse -Force $jdkZip, $jdkExtract
    Write-Ok "Installed portable JDK 21 at $JdkDir."
} else {
    Write-Ok "Portable JDK 21 already present."
}

# Step 2: Portable MongoDB 7.0
Write-Info "Step 2/6: Checking portable MongoDB 7.0..."
$MongodExe = Join-Path $MongoDir "bin\mongod.exe"
if (-not (Test-Path $MongodExe)) {
    $mongoZip = Join-Path $TempDir "mongodb-7.0.zip"
    $mongoExtract = Join-Path $TempDir "mongo_extract"
    $mongoUrl = "https://fastdl.mongodb.org/windows/mongodb-windows-x86_64-7.0.50.zip"
    try {
        $manifest = Invoke-RestMethod -Uri "https://downloads.mongodb.org/current.json" -UseBasicParsing
        $v70 = $manifest.versions | Where-Object { $_.version -like "7.0.*" } | Select-Object -First 1
        if ($v70) {
            $dl = $v70.downloads | Where-Object { $_.target -eq "windows" -and $_.arch -eq "x86_64" -and $_.archive.url -like "*.zip" -and $_.archive.url -notlike "*enterprise*" } | Select-Object -First 1
            if ($dl -and $dl.archive.url) { $mongoUrl = $dl.archive.url }
        }
    } catch {
        Write-Warn "Could not query current.json; using fallback MongoDB 7.0 URL."
    }
    Write-Info "Downloading $mongoUrl..."
    Invoke-DownloadFile -Url $mongoUrl -OutFile $mongoZip
    if (Test-Path $mongoExtract) { Remove-Item -Recurse -Force $mongoExtract }
    Expand-Archive -Path $mongoZip -DestinationPath $mongoExtract -Force
    $inner = Get-ChildItem -Path $mongoExtract -Directory | Select-Object -First 1
    if (Test-Path $MongoDir) { Remove-Item -Recurse -Force $MongoDir }
    Move-Item -Path $inner.FullName -Destination $MongoDir
    Remove-Item -Recurse -Force $mongoZip, $mongoExtract
    Write-Ok "Installed portable MongoDB 7.0 at $MongoDir."
} else {
    Write-Ok "Portable MongoDB 7.0 already present."
}

# Step 3: AstaPS server JAR
Write-Info "Step 3/6: Installing AstaPS server binary (grasscutter.jar)..."
$TargetJar = Join-Path $ServerDir "grasscutter.jar"
if ($JarPath -and (Test-Path $JarPath)) {
    Copy-Item -Force $JarPath $TargetJar
    Write-Ok "Copied grasscutter.jar from $JarPath."
} elseif (-not (Test-Path $TargetJar) -or $ForceUpdate) {
    $resolvedUrl = $JarUrl
    if (-not $resolvedUrl) {
        $rel = Invoke-RestMethod -Uri "https://api.github.com/repos/MeChen618/AstaPS/releases/latest" -Headers @{ "User-Agent" = "genshin-local-server" } -UseBasicParsing
        $asset = $rel.assets | Where-Object { $_.name -like "*.jar" } | Select-Object -First 1
        if (-not $asset) { throw "Could not find .jar asset in latest MeChen618/AstaPS release." }
        $resolvedUrl = $asset.browser_download_url
        Write-Info "Latest AstaPS release: $($rel.tag_name)"
    }
    Write-Info "Downloading $resolvedUrl..."
    Invoke-DownloadFile -Url $resolvedUrl -OutFile $TargetJar
    Write-Ok "Downloaded grasscutter.jar."
} else {
    Write-Ok "grasscutter.jar already present (use -ForceUpdate to re-download)."
}

# Step 4: Game Resources
Write-Info "Step 4/6: Installing game server resources (~500 MB)..."
$ResDir = Join-Path $ServerDir "resources"
if (-not (Test-Path (Join-Path $ResDir "ExcelBinOutput")) -or $ForceUpdate) {
    $resZipPath = Join-Path $TempDir "AstaPS-Resource.zip"
    if ($ResourcesZip -and (Test-Path $ResourcesZip)) {
        Copy-Item -Force $ResourcesZip $resZipPath
    } else {
        Write-Info "Downloading $ResourcesUrl..."
        Invoke-DownloadFile -Url $ResourcesUrl -OutFile $resZipPath
    }
    $resExtract = Join-Path $TempDir "res_extract"
    if (Test-Path $resExtract) { Remove-Item -Recurse -Force $resExtract }
    if (Get-Command tar.exe -ErrorAction SilentlyContinue) {
        New-Item -ItemType Directory -Force -Path $resExtract | Out-Null
        & tar.exe -xf $resZipPath -C $resExtract
        if ($LASTEXITCODE -ne 0) { Expand-Archive -Path $resZipPath -DestinationPath $resExtract -Force }
    } else {
        Expand-Archive -Path $resZipPath -DestinationPath $resExtract -Force
    }
    $inner = Get-ChildItem -Path $resExtract -Directory | Select-Object -First 1
    if (Test-Path $ResDir) { Remove-Item -Recurse -Force $ResDir }
    Move-Item -Path $inner.FullName -Destination $ResDir
    Remove-Item -Recurse -Force $resZipPath, $resExtract
    if ($ForceUpdate -and (Test-Path (Join-Path $ServerDir "cache"))) {
        Remove-Item -Recurse -Force (Join-Path $ServerDir "cache")
    }
    Write-Ok "Extracted resources to $ResDir."
} else {
    Write-Ok "Resources already present at $ResDir."
}

# Step 5: Compile runtime patches
Write-Info "Step 5/6: Building runtime classpath patches (KCP inventory chunking + Statue quest 303 fix)..."
$PatchOut = Join-Path $ServerDir "patch_out"
if (Test-Path $PatchOut) { Remove-Item -Recurse -Force $PatchOut }
New-Item -ItemType Directory -Force -Path $PatchOut | Out-Null

$PatchJava = Join-Path $RepoRoot "patches\emu\grasscutter\server\packet\send\PacketPlayerStoreNotify.java"
if (Test-Path $PatchJava) {
    & $JavacExe -cp $TargetJar -d $PatchOut $PatchJava
    if ($LASTEXITCODE -eq 0) {
        Write-Ok "Compiled KCP-safe PacketPlayerStoreNotify override."
    } else {
        Write-Warn "Skipped PacketPlayerStoreNotify patch (JAR signature differs)."
    }
}

$qTmp = Join-Path $TempDir "qpatch"
if (Test-Path $qTmp) { Remove-Item -Recurse -Force $qTmp }
New-Item -ItemType Directory -Force -Path $qTmp | Out-Null
Push-Location $qTmp
try {
    & $JarExe xf $TargetJar "quests/main_quest_ids.txt" 2>$null
    $qFile = Join-Path $qTmp "quests\main_quest_ids.txt"
    if (Test-Path $qFile) {
        $qOutDir = Join-Path $PatchOut "quests"
        New-Item -ItemType Directory -Force -Path $qOutDir | Out-Null
        $lines = Get-Content $qFile | Where-Object { $_.Trim() -ne "303" }
        [System.IO.File]::WriteAllLines((Join-Path $qOutDir "main_quest_ids.txt"), $lines)
        Write-Ok "Patched quests/main_quest_ids.txt (excluded quest 303)."
    }
} finally {
    Pop-Location
    Remove-Item -Recurse -Force $qTmp -ErrorAction SilentlyContinue
}

# Step 6: Config and helper scripts
Write-Info "Step 6/6: Installing configuration and helper scripts..."
$CfgDst = Join-Path $ServerDir "config.json"
$CfgSrc = Join-Path $RepoRoot "config\config.template.json"
if (-not (Test-Path $CfgDst)) {
    Copy-Item -Force $CfgSrc $CfgDst
    Write-Ok "Created $CfgDst."
} else {
    Write-Ok "Preserved existing $CfgDst."
}

foreach ($s in @("start-server.ps1", "stop-server.ps1", "play-local.ps1", "restore-official.ps1", "backup-server.ps1")) {
    Copy-Item -Force (Join-Path $PSScriptRoot $s) (Join-Path $InstallDir $s)
}

Remove-Item -Recurse -Force $TempDir -ErrorAction SilentlyContinue

Write-Host ""
Write-Host "========================================================================"
Write-Host "Windows Local Server Installation Complete: $InstallDir"
Write-Host "========================================================================"
Write-Host "Next steps (see docs\WINDOWS.md for full details):"
Write-Host "  1. Copy your Genshin Impact Global folder to a separate local folder"
Write-Host "     (for example: D:\Games\GenshinImpact_Local) matching the server version."
Write-Host "  2. Place the compiled hk4e-patch-universal DLL as Astrolabe.dll inside"
Write-Host "     your separate local game copy (never modify your official HoYoPlay copy)."
Write-Host "  3. Start the server:   powershell -ExecutionPolicy Bypass -File `"$InstallDir\start-server.ps1`""
Write-Host "  4. Launch local game:  powershell -ExecutionPolicy Bypass -File `"$InstallDir\play-local.ps1`" -GameDir `"D:\Games\GenshinImpact_Local`""
Write-Host "  5. Stop server safely: powershell -ExecutionPolicy Bypass -File `"$InstallDir\stop-server.ps1`""
