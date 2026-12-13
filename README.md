# Genshin Impact Standalone Local Server for Android

One-command installer and runtime toolkit for running a fully standalone **Genshin Impact** private server (**AstaPS** / Grasscutter-based) directly on an ARM64 Android phone using **Termux**, **Ubuntu proot**, **MongoDB 7.0**, and **AnimeGamesProxy**.

Version-agnostic: works with the latest **AstaPS** release and any compatible Grasscutter fork/version as long as your client APK matches the server and resource pack version. Supports both **Rooted** (KernelSU / Magisk + LSPosed) and **Non-Rooted** (LSPatch + Per-App VpnService) devices. No PC is required after setup. Everything runs locally on `127.0.0.1`, isolated strictly to the Global client package (`com.miHoYo.GenshinImpact`) so regional or official clients installed side-by-side (such as `com.miHoYo.GenshinImpact.vn`) remain completely untouched.

---

## Choose Your Setup Guide

| Method | Client Hooking | Port `8088` Redirect | Guide |
|---|---|---|---|
| **Root (Recommended)** | LSPosed (original signed APK) | Automatic UID-scoped `iptables` | [docs/ROOT.md](docs/ROOT.md) |
| **No-Root** | AntiSplit-M + LSPatch (Portable) | Per-App `VpnService` (`sing-box`) | [docs/NO_ROOT.md](docs/NO_ROOT.md) |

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

## Quick Server Install (Termux)

Run this in **Termux** (works on both Root and No-Root devices):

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

After `install.sh` finishes, follow either the **[Root Setup Guide](docs/ROOT.md)** or the **[No-Root Setup Guide](docs/NO_ROOT.md)** to configure the game client.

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

- [docs/ROOT.md](docs/ROOT.md) - Rooted device setup guide (KernelSU / Magisk + LSPosed + optional regional data reuse)
- [docs/NO_ROOT.md](docs/NO_ROOT.md) - Non-rooted device setup guide (AntiSplit-M + LSPatch + sing-box Per-App VPN)
- [docs/COMMANDS.md](docs/COMMANDS.md) - Verified AstaPS command reference (including the required `=` flag syntax for `/give`)
- [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) - Common issues, backup/restore, and diagnostics

---

## Backup and Restore

All save data is stored inside the Ubuntu proot MongoDB directory:

```text
/data/data/com.termux/files/usr/var/lib/proot-distro/installed-rootfs/ubuntu/root/mongodb-data
```

Always run `~/stop-genshin.sh` before copying or restoring `mongodb-data` to avoid WiredTiger journal corruption.

---

## Upstream Credits

- Server emulator: [MeChen618/AstaPS](https://github.com/MeChen618/AstaPS) (Grasscutter fork)
- Game resources: [MeChen618/AstaPS-Resource](https://github.com/MeChen618/AstaPS-Resource)
- Android proxy module: [Xuoos/AnimeGamesProxy](https://github.com/Xuoos/AnimeGamesProxy)

---

## Disclaimer

This repository contains installer scripts, configuration templates, and server compatibility patches for personal local testing and educational use. No copyrighted game assets, binaries, or client APKs are hosted in this repository.

## License

MIT License. See [LICENSE](LICENSE).
