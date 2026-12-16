# Windows PC Setup Guide (Portable Server + Separate Game Copy)

This guide covers running a standalone **Genshin Impact** local server (**AstaPS** / Grasscutter) on **64-bit Windows (x64)** with zero system-wide services and full isolation from your official HoYoPlay account.

## Isolation Strategy

- **Portable server runtime:** `windows/install.ps1` installs portable **Temurin JDK 21** and portable **MongoDB 7.0** inside `C:\GenshinLocalServer\runtime\`. Nothing is registered as a Windows Service or added to system `PATH`.
- **Separate local game copy:** You copy your official Genshin Impact Global folder once to a separate directory (for example `D:\Games\GenshinImpact_Local`) and place the client patch DLL only inside that copy.
  - Your official HoYoPlay installation is never modified.
  - Your official client can update freely on patch day while your separate local copy stays pinned to the version supported by AstaPS.
- **Automatic Registry profile isolation:** Windows stores official login tokens (`MIHOYOSDK_ADL_PROD_*`) and settings in `HKCU\Software\miHoYo\Genshin Impact`. `play-local.ps1` automatically backs up your official Registry keys before launch, scrubs official login tokens for the local session, and restores your official Registry keys when the local game exits (with crash-safe state tracking).

---

## Prerequisites

- 64-bit Windows 10 or Windows 11 (`x86_64`)
- Free storage: ~5 GB for server/runtime + ~100-110 GB for the separate local copy of Genshin Impact Global
- **Genshin Impact Global** PC client matching the installed AstaPS server version (check the latest tag at [MeChen618/AstaPS/releases](https://github.com/MeChen618/AstaPS/releases/latest))
- **Git** and **Rust** (only required once to build `hk4e-patch-universal` from source if you do not already have a compiled `Astrolabe.dll`)

---

## Step 1: Install the Portable Local Server

Open **PowerShell** (Administrator privileges are not required):

```powershell
git clone https://github.com/KhanhNguyen9872/genshin-android-local-server.git
cd genshin-android-local-server
powershell -ExecutionPolicy Bypass -File .\windows\install.ps1
```

By default, this installs everything into `C:\GenshinLocalServer`. Pass `-InstallDir "D:\GenshinLocalServer"` to choose another drive.

The installer automatically:
1. Downloads portable **Adoptium Temurin JDK 21 (x64)**.
2. Downloads portable **MongoDB 7.0 Community (x64)**.
3. Downloads the latest **AstaPS `grasscutter.jar`** and matching **`AstaPS-Resource`** archive.
4. Compiles the KCP inventory chunking patch (`PacketPlayerStoreNotify.java`, auto-resolving the opcode for your server version) and strips quest `303` from `quests/main_quest_ids.txt`.
5. Copies `config.json` (`HTTP 127.0.0.1:8088` / `UDP 127.0.0.1:22101`) and management scripts into `C:\GenshinLocalServer`.

### Offline or Custom Version Overrides

```powershell
powershell -ExecutionPolicy Bypass -File .\windows\install.ps1 `
  -InstallDir "C:\GenshinLocalServer" `
  -JarPath "D:\Downloads\grasscutter.jar" `
  -ResourcesZip "D:\Downloads\AstaPS-Resource.zip"
```

---

## Step 2: Create a Separate Local Copy of the Game

1. Close **HoYoPlay** and **Genshin Impact** completely.
2. Locate your official Genshin Impact Global game directory (the folder containing `GenshinImpact.exe` and `GenshinImpact_Data`).
3. Copy that entire folder to a new location, for example:
   ```text
   D:\Games\GenshinImpact_Local
   ```
4. Never open the local copy through HoYoPlay, and never place patch DLLs inside your official HoYoPlay folder.

---

## Step 3: Build and Install the Client Patch (`hk4e-patch-universal`)

[KitsukiDev/hk4e-patch-universal](https://github.com/KitsukiDev/hk4e-patch-universal) is a version-agnostic Rust DLL that redirects RSA key verification, HTTP dispatch, WebView, and WinHTTP SDK login traffic directly to `http://127.0.0.1:8088` (no proxy software or root CA certificate required).

1. Install Rust via [rustup.rs](https://rustup.rs/) (or `winget install Rustlang.Rustup`) with the Visual Studio C++ Build Tools workload.
2. Clone and build `hk4e-patch-universal`:
   ```powershell
   git clone https://github.com/KitsukiDev/hk4e-patch-universal.git
   cd hk4e-patch-universal
   cargo build --release
   ```
   This produces `target\release\ext.dll`.
3. In your **separate local copy** (`D:\Games\GenshinImpact_Local`):
   - Back up the existing `Astrolabe.dll` (next to `GenshinImpact.exe` and/or inside `GenshinImpact_Data\Plugins\Astrolabe.dll`) as `Astrolabe.dll.orig`.
   - Copy `target\release\ext.dll` into `D:\Games\GenshinImpact_Local\Astrolabe.dll` (replacing the original in the local copy only).

---

## Step 4: Start the Server and Play Safely

1. Start MongoDB 7.0 and AstaPS:
   ```powershell
   powershell -ExecutionPolicy Bypass -File C:\GenshinLocalServer\start-server.ps1
   ```
   Wait for:
   ```text
   [OK]   AstaPS ready! Version=... | HTTP http://127.0.0.1:8088 | UDP 127.0.0.1:22101
   ```
   A dedicated AstaPS console window stays open so you can run GM commands directly (see [COMMANDS.md](COMMANDS.md)).

2. Launch your separate local copy with automatic Registry isolation:
   ```powershell
   powershell -ExecutionPolicy Bypass -File C:\GenshinLocalServer\play-local.ps1 -GameDir "D:\Games\GenshinImpact_Local"
   ```
   On subsequent runs, `-GameDir` is remembered automatically:
   ```powershell
   powershell -ExecutionPolicy Bypass -File C:\GenshinLocalServer\play-local.ps1
   ```
   Sign in with any username and password (accounts auto-create with full GM permissions).

3. When you finish playing:
   - Exit the game normally. `play-local.ps1` automatically saves your local settings and restores your official `HKCU\Software\miHoYo\Genshin Impact` Registry profile.
   - Stop the server cleanly so MongoDB flushes all save data:
     ```powershell
     powershell -ExecutionPolicy Bypass -File C:\GenshinLocalServer\stop-server.ps1
     ```

---

## Optional: Hard Sandbox Isolation (Sandboxie-Plus)

If you prefer kernel-level isolation of both Registry and `%USERPROFILE%\AppData\LocalLow\miHoYo\Genshin Impact` instead of Registry swapping:
1. Install [Sandboxie-Plus](https://github.com/sandboxie-plus/Sandboxie/releases/latest) (open-source).
2. Create a standard sandbox (e.g., `GenshinLocal`) with localhost network access enabled (`127.0.0.1`).
3. Run `D:\Games\GenshinImpact_Local\GenshinImpact.exe` inside that sandbox while `start-server.ps1` is running on the host.

---

## Backup, Recovery, and Upgrades

- **Cold backup:**
  ```powershell
  powershell -ExecutionPolicy Bypass -File C:\GenshinLocalServer\backup-server.ps1
  ```
  Saves `mongodb-data`, `config.json`, and `profiles\` into `C:\GenshinLocalServer\backups\`.
- **Emergency Registry restore (if Windows crashed while playing locally):**
  ```powershell
  powershell -ExecutionPolicy Bypass -File C:\GenshinLocalServer\restore-official.ps1
  ```
- **Upgrade server to a newer AstaPS release:**
  1. Run `backup-server.ps1` (stops server and backs up MongoDB).
  2. Run `windows\install.ps1 -InstallDir "C:\GenshinLocalServer" -ForceUpdate`.
  3. Update your separate local game copy to match the new server version (re-apply `Astrolabe.dll`).
- **Cross-device save transfer (Android <-> Windows):**
  Because both platforms run MongoDB 7.0 with the same AstaPS schema, you can copy `mongodb-data` directly between Android (`~/backups/`) and Windows (`C:\GenshinLocalServer\mongodb-data`) while both servers are stopped.
