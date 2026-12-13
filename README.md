# Genshin Impact 7.2.0 Standalone Local Server for Android

One-command installer and runtime toolkit for running a fully standalone **Genshin Impact 7.2.0** private server (**AstaPS**) directly on a rooted ARM64 Android phone using **Termux**, **Ubuntu proot**, **MongoDB 7.0**, and **LSPosed (AnimeGamesProxy)**.

No PC is required after installation. Everything runs locally on `127.0.0.1`, isolated strictly to the Global client package (`com.miHoYo.GenshinImpact`) so regional or official accounts installed side-by-side (such as `com.miHoYo.GenshinImpact.vn`) remain completely untouched.

---

## Architecture

```text
+-------------------------------------------------------------------+
| Android (arm64-v8a, Rooted with KernelSU / Magisk + LSPosed)      |
|                                                                   |
|  Genshin Impact Global 7.2.0 (com.miHoYo.GenshinImpact)           |
|    |-- LSPosed: AnimeGamesProxy v4.6 (HTTP/RSA/SSL hooks)         |
|    |-- iptables NAT OUTPUT (UID-scoped tcp:8088 -> 127.0.0.1:8088)|
|    v                                                              |
|  Termux (com.termux)                                              |
|    |-- tmux: genshin        -> OpenJDK 21 + AstaPS 7.2.x          |
|    |      |-- HTTP Dispatch : 127.0.0.1:8088                      |
|    |      |-- KCP Game UDP  : 127.0.0.1:22101                     |
|    |      +-- Classpath overrides (~/astaps/patch_out)            |
|    +-- tmux: genshin-mongo  -> proot Ubuntu + MongoDB 7.0         |
|           +-- WiredTiger DB : 127.0.0.1:27017                     |
+-------------------------------------------------------------------+
```

---

## Included Fixes and Patches

Running Grasscutter/AstaPS standalone on modern Android (Android 14-16) hits several platform and protocol edge cases. This repository automates fixes for all of them:

1. **MongoDB 7.0 pinned over 8.0 on Android ARM64:** MongoDB 8.0 uses `tcmalloc-google`, which aborts on Android's 39-bit ARM64 virtual address space (`MmapAligned() failed`). The installer pins `mongodb-org-server` 7.0 (`jammy/mongodb-org/7.0`), which runs cleanly in proot.
2. **UID-scoped `iptables` combo-token redirect:** `AnimeGamesProxy v4.6` rewrites the destination port of `/combo/granter/login/v2/login` to `8088` without rewriting the resolved CloudFront IP, causing a post-login timeout. `start-genshin.sh` dynamically resolves the UID of `com.miHoYo.GenshinImpact` and redirects only that UID's outbound TCP port `8088` traffic to `127.0.0.1:8088`. `stop-genshin.sh` removes the rule cleanly.
3. **KCP-safe inventory chunking (`PacketPlayerStoreNotify.java`):** `kcp-highway` drops any single message exceeding 255 segments (`349,860` bytes / ~341 KB). Unpatched `PacketPlayerStoreNotify` serializes the entire bag into one packet, breaking login when an account holds thousands of artifacts. Our classpath override caps the initial store packet at `200 KB` (prioritizing equipped items and non-relics) and streams overflow items in `<= 160 KB` `StoreItemChangeNotify` batches.
4. **Statue of the Seven interaction preservation:** AstaPS's bundled `quests/main_quest_ids.txt` includes hidden quest `303`, which controls Statue of the Seven interactions worldwide. Running `/quest forcefinish all` would disable all Statues. The installer strips `303` from the classpath-overridden quest list and includes `fix-statue.sh` to repair existing saves.
5. **Android Phantom Process Killer mitigation:** Automatically disables Android 12+ phantom process killing during install when root is available so Android does not terminate `mongod` or `java` in the background.

---

## Requirements

- **Device:** Android `arm64-v8a` (`aarch64`), recommended 12 GB+ RAM (client uses ~3.2 GB, server + MongoDB ~1.5 GB)
- **Root:** KernelSU or Magisk (grant root permission to Termux)
- **Xposed:** LSPosed active
- **Apps:**
  - [Termux](https://github.com/termux/termux-app/releases) (GitHub or F-Droid build; do not use the deprecated Play Store build)
  - [AnimeGamesProxy v4.6](https://github.com/Xuoos/AnimeGamesProxy/releases/latest)
  - Genshin Impact Global `7.2.0` (`com.miHoYo.GenshinImpact`, `arm64-v8a`)

---

## Quick Install

Open **Termux** on your Android device and run:

```bash
curl -fsSL https://raw.githubusercontent.com/KhanhNguyen9872/genshin-android-local-server/main/install.sh | bash
```

Or clone manually and run:

```bash
pkg install -y git
git clone https://github.com/KhanhNguyen9872/genshin-android-local-server.git
cd genshin-android-local-server
bash install.sh
```

### Offline / Pre-Downloaded Overrides

If you already downloaded `grasscutter.jar` or `AstaPS-Resource.zip`, pass them via environment variables to skip re-downloading:

```bash
ASTAPS_JAR=/sdcard/Download/grasscutter.jar \
ASTAPS_RES_ZIP=/sdcard/Download/AstaPS-Resource.zip \
bash install.sh
```

---

## Client Configuration (LSPosed + AnimeGamesProxy)

1. Open **LSPosed Manager** -> **Modules** -> **AnimeGamesProxy**.
2. Enable the module and select **only** `com.miHoYo.GenshinImpact`. Do not select regional or official packages you want to keep unmodified.
3. Start the server in Termux:
   ```bash
   ~/start-genshin.sh
   ```
4. Launch **Genshin Impact Global**, tap the **AnimeGamesProxy** floating menu, and set:

| Setting | Value |
|---|---|
| Server URL | `http://127.0.0.1:8088` |
| Proxy Enabled | `ON` |
| RSA Patch | `ON` |
| Bypass SSL Certificate Verify | `ON` |
| Fix Connection Timeout | `ON` |

5. Restart the game if prompted, then sign in with any username and password. Accounts are created automatically with full GM permissions (`["*"]`).

---

## Daily Usage

| Script | Description |
|---|---|
| `~/start-genshin.sh` | Applies UID-scoped iptables rule, starts MongoDB 7.0, and launches AstaPS (`-Xmx2048m`) |
| `~/stop-genshin.sh` | Sends `stop` to flush saves, stops AstaPS and MongoDB, removes iptables rule |
| `~/status-genshin.sh` | Prints port, tmux session, and iptables status |
| `~/give-artifacts.sh [count] [uid]` | Grants `count` standard 5-star 4-substat Lv.0 artifacts per slot across all 47 sets plus EXP bottles |
| `~/fix-statue.sh [uid]` | Removes quest `303` from `forcedFinishedQuests` in MongoDB to restore Statue of the Seven interactions |
| `~/clean-trial-relics.sh [uid]` | Deletes inflated 2.5x Trial 5-star relics (`appendPropDepotId != 501`) left over from `/give all` |

### Server Console

Attach to the live AstaPS console in Termux:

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

- [docs/COMMANDS.md](docs/COMMANDS.md) - Verified AstaPS 7.2.x command reference (including the required `=` flag syntax for `/give`)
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
- Android LSPosed proxy: [Xuoos/AnimeGamesProxy](https://github.com/Xuoos/AnimeGamesProxy)

---

## Disclaimer

This repository contains installer scripts, configuration templates, and server compatibility patches for personal local testing and educational use. No copyrighted game assets, binaries, or client APKs are hosted in this repository.

## License

MIT License. See [LICENSE](LICENSE).
