# Genshin Impact Standalone Local Server (Android & Windows)

One-command installer and runtime toolkit for running a fully standalone **Genshin Impact** private server (**AstaPS** / Grasscutter-based) locally on **ARM64 Android** (Termux + Ubuntu proot + MongoDB 7.0) or **64-bit Windows** (portable JDK 21 + portable MongoDB 7.0, no Windows Services).

Version-agnostic: works with the latest **AstaPS** release and any compatible Grasscutter fork/version as long as your client matches the server and resource pack version. Everything runs locally on `127.0.0.1` and stays strictly isolated from official or regional accounts installed on the same device.

---

## Screenshots

| Local Server Connected (`127.0.0.1:8088`) | In-Game (`AstaPS 7.3.0`) |
|---|---|
| ![Server Status](docs/images/preview-server-status.jpg) | ![In-Game Screenshot](docs/images/preview-ingame.jpg) |

---

## Choose Your Setup Guide

| Platform / Method | Client Patching / Hooking | Isolation & Redirect | Guide |
|---|---|---|---|
| **Android Root (Recommended)** | LSPosed + AnimeGamesProxy (original APK) | Automatic UID-scoped `iptables` | [docs/ROOT.md](docs/ROOT.md) |
| **Android No-Root** | AntiSplit-M + LSPatch (Portable) | Per-App `VpnService` (`sing-box`) | [docs/NO_ROOT.md](docs/NO_ROOT.md) |
| **Windows PC (x64)** | `hk4e-patch-universal` (`Astrolabe.dll`) | Separate game copy + auto Registry swap | [docs/WINDOWS.md](docs/WINDOWS.md) |
| **AI Agent Auto-Setup** | Automated setup / upgrade via AI assistant | Full safety runbook for agents | [AGENTS.md](AGENTS.md) |

---

## Architecture

```text
+-------------------------------------------------------------------+
| Android (arm64-v8a)                                               |
|                                                                   |
|  Genshin Impact Global (com.miHoYo.GenshinImpact)                 |
|    |-- Hook:     LSPosed (Root) or LSPatch (No-Root)              |
|    |             with AnimeGamesProxy (HTTP/RSA/SSL)              |
|    |-- Redirect: UID-scoped iptables (Root) or                    |
|    |             Per-App sing-box TUN (No-Root)                   |
|    |             tcp:8088 -> 127.0.0.1:8088                       |
|    v                                                              |
|  Termux (com.termux, no root required for server stack)           |
|    |-- tmux: genshin        -> OpenJDK 21 + AstaPS / Grasscutter  |
|    |      |-- HTTP Dispatch : 127.0.0.1:8088                      |
|    |      |-- KCP Game UDP  : 127.0.0.1:22101                     |
|    |      +-- Classpath overrides (~/astaps/patch_out)            |
|    +-- tmux: genshin-mongo  -> proot Ubuntu + MongoDB 7.0         |
|           +-- WiredTiger DB : 127.0.0.1:27017                     |
+-------------------------------------------------------------------+
```

---

## Quick Install

### Android (Termux - Root and No-Root)

Install **Termux** from [GitHub Releases](https://github.com/termux/termux-app/releases/latest) (do not use the deprecated Play Store build), then run:

```bash
curl -fsSL https://raw.githubusercontent.com/KhanhNguyen9872/genshin-android-local-server/main/install.sh | bash
```

Or clone manually:

```bash
pkg install -y git
git clone https://github.com/KhanhNguyen9872/genshin-android-local-server.git
cd genshin-android-local-server
bash install.sh
```

After `install.sh` finishes, follow [docs/ROOT.md](docs/ROOT.md) or [docs/NO_ROOT.md](docs/NO_ROOT.md) to configure the game client.

### Windows PC (64-bit PowerShell)

```powershell
git clone https://github.com/KhanhNguyen9872/genshin-android-local-server.git
cd genshin-android-local-server
powershell -ExecutionPolicy Bypass -File .\windows\install.ps1
```

Then follow [docs/WINDOWS.md](docs/WINDOWS.md) to set up a separate local game copy and `hk4e-patch-universal`.

### Letting an AI Agent Set It Up For You

Point any coding agent (Claude Code, Cursor, Antigravity, Codex) at this repository. It will follow [AGENTS.md](AGENTS.md) for preflight checks, strict isolation of official accounts, and step-by-step verification. For Android remote setup from a PC, enable SSH in Termux first:

```bash
pkg update -y && pkg install -y openssh
passwd
sshd
whoami && ifconfig 2>/dev/null | grep -E "inet "
```

### Custom Version / Offline Overrides

By default, `install.sh` fetches the latest `MeChen618/AstaPS` release and matching `AstaPS-Resource` archive. To install a specific server version, a different Grasscutter fork, or pre-downloaded local files, pass overrides via environment variables:

```bash
ASTAPS_JAR=/sdcard/Download/grasscutter.jar \
ASTAPS_RES_ZIP=/sdcard/Download/Resources.zip \
bash install.sh
```

Or point to custom download URLs:

```bash
ASTAPS_JAR_URL=https://example.com/grasscutter.jar \
ASTAPS_RES_URL=https://example.com/Resources.zip \
bash install.sh
```

---

## Included Fixes and Patches

Running Grasscutter/AstaPS standalone on modern Android (Android 14-16) hits several platform and protocol edge cases. This repository automates fixes for all of them:

1. **MongoDB 7.0 pinned over 8.0 on Android ARM64:** MongoDB 8.0 uses `tcmalloc-google`, which aborts on Android's 39-bit ARM64 virtual address space (`MmapAligned() failed`). The installer pins `mongodb-org-server` 7.0 (`jammy/mongodb-org/7.0`), which runs cleanly in proot.
2. **Combo-token port `8088` redirect:** `AnimeGamesProxy v4.6` rewrites the destination port of `/combo/granter/login/v2/login` to `8088` without rewriting the resolved CloudFront IP, causing a post-login timeout. On rooted phones, `start-genshin.sh` applies a UID-scoped `iptables` rule automatically; on non-rooted phones, [config/sing-box-noroot.json](config/sing-box-noroot.json) handles the same redirect via Android's Per-App `VpnService`.
3. **KCP-safe inventory chunking ([PacketPlayerStoreNotify.java](patches/emu/grasscutter/server/packet/send/PacketPlayerStoreNotify.java)):** `kcp-highway` drops any single message exceeding 255 segments (`349,860` bytes / ~341 KB). Unpatched `PacketPlayerStoreNotify` serializes the entire bag into one packet, breaking login when an account holds thousands of artifacts. Our classpath override caps the initial store packet at `200 KB` (prioritizing equipped items and non-relics) and streams overflow items in `<= 160 KB` `StoreItemChangeNotify` batches.
4. **Statue of the Seven interaction preservation:** AstaPS's bundled `quests/main_quest_ids.txt` includes hidden quest `303`, which controls Statue of the Seven interactions worldwide. Running `/quest forcefinish all` would disable all Statues. The installer strips `303` from the classpath-overridden quest list and includes `fix-statue.sh` to repair existing saves.
5. **Android Phantom Process Killer mitigation:** Automatically disables Android 12+ phantom process killing during install when root is available, with non-root instructions in [docs/NO_ROOT.md](docs/NO_ROOT.md).

---

## Daily Usage

| Script | Description |
|---|---|
| `~/start-genshin.sh` | Applies UID-scoped iptables rule (if rooted), starts MongoDB 7.0, and launches AstaPS (`-Xmx2048m`) |
| `~/stop-genshin.sh` | Sends `stop` to flush saves, stops AstaPS and MongoDB, removes iptables rule |
| `~/status-genshin.sh` | Prints port, tmux session, and iptables status |
| `~/give-artifacts.sh [count] [uid]` | Dynamically discovers all standard 5-star 4-substat sets from installed resources and grants `count` Lv.0 pieces per slot plus EXP bottles |
| `~/fix-statue.sh [uid]` | Removes quest `303` from `forcedFinishedQuests` in MongoDB to restore Statue of the Seven interactions |
| `~/clean-trial-relics.sh [uid]` | Deletes inflated 2.5x Trial 5-star relics (`appendPropDepotId != 501`) left over from `/give all` |
| `~/backup-genshin.sh [dir]` | Stops the server cleanly and archives `mongodb-data`, `config.json`, patches, and scripts |
| `~/upgrade-genshin.sh` | Runs a cold backup, downloads the latest AstaPS + resources, recompiles patches, and restarts |

### Server Console

```bash
tmux attach -t genshin
```

Detach without stopping the server: press `Ctrl+B`, then `D`.

### Ports

| Service | Protocol | Address |
|---|---|---|
| AstaPS HTTP Dispatch | TCP | `127.0.0.1:8088` |
| AstaPS Game Server (KCP) | UDP | `127.0.0.1:22101` |
| MongoDB 7.0 | TCP | `127.0.0.1:27017` |

---

## Documentation

- [AGENTS.md](AGENTS.md) - Automated setup, safety rules, and verification runbook for AI agents
- [docs/ROOT.md](docs/ROOT.md) - Rooted Android setup guide (KernelSU / Magisk + LSPosed + optional regional data reuse)
- [docs/NO_ROOT.md](docs/NO_ROOT.md) - Non-rooted Android setup guide (AntiSplit-M + LSPatch + sing-box Per-App VPN)
- [docs/WINDOWS.md](docs/WINDOWS.md) - Windows PC portable setup guide (separate game copy + automatic Registry profile swap)
- [docs/COMMANDS.md](docs/COMMANDS.md) - Verified AstaPS command reference (including the required `=` flag syntax for `/give`)
- [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) - Common issues, SELinux recovery, backup/restore, and diagnostics

---

## Backup, Restore, and Upgrading

- **Android backup:** run `~/backup-genshin.sh` (stops the server cleanly and saves archives under `~/backups/`).
- **Android upgrade to a new game version:** run `~/upgrade-genshin.sh` (creates a cold backup, pulls the latest AstaPS + resources, recompiles `PacketPlayerStoreNotify` for the new opcode, and restarts), then update your Global APK to match.
- **Windows backup:** run `C:\GenshinLocalServer\backup-server.ps1`.
- **Manual restore (Android):** stop the server with `~/stop-genshin.sh`, then extract `mongodb-data.tar.gz` into `/root/` inside Ubuntu proot:
  ```bash
  proot-distro login ubuntu --bind "$HOME/backups/<backup-dir>:/backup" -- bash -c "rm -rf /root/mongodb-data && tar -xzf /backup/mongodb-data.tar.gz -C /root"
  ```

---

## Upstream Credits

- Server emulator: [MeChen618/AstaPS](https://github.com/MeChen618/AstaPS) (Grasscutter fork)
- Game resources: [MeChen618/AstaPS-Resource](https://github.com/MeChen618/AstaPS-Resource)
- Android proxy module: [Xuoos/AnimeGamesProxy](https://github.com/Xuoos/AnimeGamesProxy)
- Windows client patch: [KitsukiDev/hk4e-patch-universal](https://github.com/KitsukiDev/hk4e-patch-universal)

---

## Disclaimer

This repository contains installer scripts, configuration templates, and server compatibility patches for personal local testing and educational use. No copyrighted game assets, binaries, or client APKs are hosted in this repository.

## License

MIT License. See [LICENSE](LICENSE).
