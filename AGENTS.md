# AI Agent Setup & Automation Runbook

This file is written for AI coding agents (Claude Code, Cursor, Antigravity, Codex, etc.) assisting a user with installing, upgrading, or troubleshooting this local Genshin Impact server on **Android** or **Windows**.

Read this entire file before running commands on the user's device.

---

## 1. Hard Safety Rules (Never Violate)

1. **Never touch official or regional game clients:**
   - On Android, strictly scope all hooking (LSPosed / LSPatch), `iptables`, and file operations to `com.miHoYo.GenshinImpact` (Global). Never modify, hook, force-stop, or write inside regional clients such as `com.miHoYo.GenshinImpact.vn`, `com.miHoYo.Yuanshen`, etc. Reading read-only asset folders from a matching-version regional client is permitted only when explicitly requested by the user.
   - On Windows, never modify the user's official HoYoPlay game installation directory. Always operate on a separate copy of the game directory and isolate `HKCU\Software\miHoYo\Genshin Impact` via `windows/play-local.ps1` (or Sandboxie-Plus).
2. **Never create or edit Termux files as `root` (`su`):**
   - Running `adb shell su -c ...` to install packages or write files inside `/data/data/com.termux/files/` corrupts Android SELinux file contexts (`u:object_r:system_data_file` instead of `u:object_r:app_data_file:...`), breaking `tmux`, `proot-distro`, and shared libraries with `Permission denied`.
   - Always execute Termux commands as the Termux app user (`u0_aXXX`) over Termux `sshd` (port `8022`), reserving `su -c` strictly for Android system operations (`iptables`, `device_config`, `dumpsys`, `/data/media/0/Android/data/...`).
3. **Never copy or restore `mongodb-data` while `mongod` is running:**
   - Always run `~/stop-genshin.sh` (Android) or `stop-server.ps1` (Windows) before backing up or restoring MongoDB files to prevent WiredTiger journal corruption.
4. **Always pin MongoDB 7.0 on Android ARM64:**
   - Do not upgrade to MongoDB 8.0 inside Termux/Ubuntu proot. MongoDB 8.0 uses `tcmalloc-google`, which aborts on Android's 39-bit ARM64 virtual address space (`MmapAligned() failed`).
5. **Always match client version to server version:**
   - Before installing or upgrading, check the latest AstaPS tag (`https://api.github.com/repos/MeChen618/AstaPS/releases/latest`, e.g. `7.3.188` -> game client `7.3.0`). A client newer or older than the server major.minor version cannot log in.

---

## 2. Preflight Discovery (Ask / Inspect Before Acting)

Ask the user at most these four questions before starting:
1. Target platform: **Android (Rooted)**, **Android (Non-Rooted)**, or **Windows PC**?
2. Do they already have an official/regional Genshin Impact account installed on the same device? (If yes, confirm its package name or Windows folder so it remains completely untouched.)
3. For Android: have they enabled **Termux SSH** (recommended for automated remote setup from PC)?
4. Free storage available (~65 GB on Android; ~105 GB for a separate Windows game copy + ~5 GB for server/runtime)?

### Enabling Termux SSH (Give This to Non-Technical Android Users)
Ask the user to install **Termux** from GitHub (`https://github.com/termux/termux-app/releases/latest`, NOT Google Play), open it, and run:

```bash
pkg update -y && pkg install -y openssh
passwd
sshd
whoami && ifconfig 2>/dev/null | grep -E "inet "
```

Have the user share their **username** (`u0_aXXX`), **LAN IP** (`192.168.x.x`), and **password**. Connect via `ssh -p 8022 <user>@<ip>`.

Note: If the user's PC runs a VPN or Tailscale Exit Node without Local Network Access enabled, `192.168.x.x:8022` will time out. Ask the user to enable Local Network Access or temporarily disable the exit node.

---

## 3. Automated Execution Workflows

### Workflow A: Android (Rooted - KernelSU / Magisk + LSPosed)
1. **Preflight checks over SSH:**
   ```bash
   uname -m                                      # must be aarch64
   df -h ~ | tail -1                             # verify free space
   su -c "id"                                    # verify root granted to Termux
   curl -fsSL https://api.github.com/repos/MeChen618/AstaPS/releases/latest | grep tag_name
   ```
2. **Run installer as Termux user (not `su`):**
   ```bash
   curl -fsSL https://raw.githubusercontent.com/KhanhNguyen9872/genshin-android-local-server/main/install.sh | bash
   ```
3. **Pause for user UI actions:**
   - Set Termux Battery Usage to **Unrestricted**.
   - Install **AnimeGamesProxy** (`https://github.com/Xuoos/AnimeGamesProxy/releases/latest`) and **Genshin Impact Global** (`com.miHoYo.GenshinImpact`, `arm64-v8a`) matching the AstaPS version. Disable Play Store auto-update for Genshin Impact.
   - In **LSPosed Manager**, enable AnimeGamesProxy **ONLY** for `com.miHoYo.GenshinImpact`.
4. **Game resources (~65 GB):**
   - Either let the user download in-game with AnimeGamesProxy **Proxy = OFF**, OR if they have a regional client on the **exact same `versionName`** and explicitly request copying assets, use `rsync -rlt --delete` on ONLY the read-only asset folders and revision files (never copy `UidInfo.txt`, `DownloadPref`, `sdk/`, or `shared_prefs`), then `chown -R <GI_UID>:1078` and `chmod -R 770`.
5. **Start & verify:**
   ```bash
   ~/start-genshin.sh
   ~/status-genshin.sh
   curl -fsS http://127.0.0.1:8088/status/server
   ```
   Confirm `retcode: 0`, port `8088` UP, `27017` UP, and UID-scoped `iptables` rule UP.
6. **Instruct user to configure AnimeGamesProxy floating menu:**
   - Server URL: `http://127.0.0.1:8088`
   - Proxy Enabled: `ON`
   - RSA Patch: `ON`
   - Bypass SSL Certificate Verify: `ON`
   - Fix Connection Timeout: `ON`
   - Restart game and log in with any username/password (auto-creates GM account).

### Workflow B: Android (Non-Rooted - LSPatch + sing-box)
1. Have the user disable Android Phantom Process Killer (Android 14+: Developer Options -> **Disable child process restrictions**; Android 12-13: one-time ADB commands in [docs/NO_ROOT.md](docs/NO_ROOT.md)) and set Termux battery to **Unrestricted**.
2. Run `install.sh` in Termux (it skips root-only `su` calls cleanly).
3. Guide the user through the manual APK patching & VPN UI steps in [docs/NO_ROOT.md](docs/NO_ROOT.md):
   - Merge `.xapk`/split APKs with **AntiSplit-M**.
   - Patch with **LSPatch (JingMatrix)** in **Local (Portable)** mode embedding **AnimeGamesProxy**.
   - Download game assets once with Proxy OFF.
   - Import `config/sing-box-noroot.json` into **sing-box for Android (SFA)** (strictly scoped to `com.miHoYo.GenshinImpact`).
4. Start server (`~/start-genshin.sh`), enable sing-box profile, configure AnimeGamesProxy to `http://127.0.0.1:8088`, and verify login in `~/astaps/logs/server.log`.

### Workflow C: Windows PC (Portable Runtime + Separate Game Copy)
1. Clone the repository on Windows and run:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\windows\install.ps1
   ```
   This installs portable **JDK 21**, portable **MongoDB 7.0**, latest **AstaPS**, matching **AstaPS-Resource**, and compiles the KCP/Statue patches into `C:\GenshinLocalServer` with zero Windows Services.
2. Guide the user to copy their official Genshin Impact Global folder to a **separate folder** (for example `D:\Games\GenshinImpact_Local`) so the official HoYoPlay install stays untouched and can update independently.
3. Build `KitsukiDev/hk4e-patch-universal` (`cargo build --release` -> `target\release\ext.dll`) and place it as `Astrolabe.dll` inside the **separate local game copy** (keeping a backup of the original DLL).
4. Start the server and launch via the Registry-isolating launcher:
   ```powershell
   powershell -ExecutionPolicy Bypass -File C:\GenshinLocalServer\start-server.ps1
   powershell -ExecutionPolicy Bypass -File C:\GenshinLocalServer\play-local.ps1 -GameDir "D:\Games\GenshinImpact_Local"
   ```
5. Verify `http://127.0.0.1:8088/status/server` returns `retcode: 0` and confirm `profiles\official.reg` is restored cleanly after the game exits.

---

## 4. Verification & Post-Login Checklist

After the user logs in for the first time, check server logs (`~/astaps/logs/server.log` on Android or `C:\GenshinLocalServer\astaps\logs\server.log` on Windows):
- Confirm `PlayerStoreNotify chunked` appears once inventory grows large (proves KCP patch compiled with matching version opcode).
- Remind the user about AstaPS `/give` syntax: always use `=` (`-n=999`, `-l=90`, `-r=5`), never spaces.
- If the user runs `/give all`, remind them to run `~/clean-trial-relics.sh <uid>` afterward to remove inflated 2.5x Trial 5-star artifacts.
- For future version upgrades on Android, use `~/upgrade-genshin.sh` (runs cold backup, updates server/resources, cleans `patch_out` and `cache`, recompiles patches, and restarts).
