# Rooted Device Setup Guide (KernelSU / Magisk + LSPosed)

This guide covers running the standalone Genshin Impact local server on a rooted `arm64-v8a` Android device using **LSPosed** and automatic UID-scoped `iptables` redirection.

The Root method keeps the original signed client APK untouched, requires no VPN slot, and allows side-by-side installation alongside regional official clients (such as `com.miHoYo.GenshinImpact.vn`) with zero interference.

---

## Prerequisites

- Rooted `arm64-v8a` Android device (KernelSU or Magisk)
- **LSPosed** installed and active
- **Termux** ([GitHub Releases](https://github.com/termux/termux-app/releases/latest) or F-Droid; do **not** use the deprecated Play Store build) with root permission granted in KernelSU or Magisk
- **AnimeGamesProxy** APK ([releases](https://github.com/Xuoos/AnimeGamesProxy/releases/latest))
- **Genshin Impact Global** (`com.miHoYo.GenshinImpact`, `arm64-v8a`) matching the installed AstaPS server version
  - Check the latest supported game version at [MeChen618/AstaPS/releases](https://github.com/MeChen618/AstaPS/releases/latest) (for example, tag `7.3.188` requires client `7.3.0`).
  - **Disable Play Store auto-update** for Genshin Impact Global so an official update does not break version matching before AstaPS updates.

---

## Step 1: Install the Local Server in Termux

Open **Termux** and run:

```bash
curl -fsSL https://raw.githubusercontent.com/KhanhNguyen9872/genshin-android-local-server/main/install.sh | bash
```

During installation, `install.sh` will automatically:
1. Install `openjdk-21`, `proot-distro`, `tmux`, `unzip`, `curl`, and `git`.
2. Disable Android's Phantom Process Killer via `su`.
3. Provision Ubuntu proot with **MongoDB 7.0** (`jammy/mongodb-org/7.0`).
4. Download the latest AstaPS `grasscutter.jar` and matching game resources (or use your custom version via `ASTAPS_JAR` / `ASTAPS_RES_ZIP`).
5. Compile the KCP inventory chunking patch (`PacketPlayerStoreNotify.java`) and strip quest `303` from `quests/main_quest_ids.txt`.
6. Deploy `~/start-genshin.sh`, `~/stop-genshin.sh`, and utility scripts.

Set Termux battery usage to **Unrestricted** in Android Settings so background processes remain active during gameplay.

---

## Step 2: Configure LSPosed (Strict Package Isolation)

1. Install **AnimeGamesProxy** and **Genshin Impact Global** (matching your server version).
2. Open **LSPosed Manager** -> **Modules** -> **AnimeGamesProxy**.
3. Enable the module and check **only** `com.miHoYo.GenshinImpact`.
4. Do **not** check any regional/official client (for example, `com.miHoYo.GenshinImpact.vn`).
5. Force-stop `com.miHoYo.GenshinImpact` after changing LSPosed scope.

---

## Step 3: Game Resources (~62 GB)

Choose one of two options:

### Option A: Download Normally
Launch Genshin Impact Global with **Proxy Enabled = OFF** in AnimeGamesProxy, allow it to download the ~62 GB game resources, then close the game and proceed to Step 4.

### Option B: Reuse Clean Resources from an Existing Regional Client of the Same Version (Optional)
If you already have a regional client on the **exact same game version** (for example, `com.miHoYo.GenshinImpact.vn`) installed on the same device, you can copy only the read-only resource folders without touching your regional account or SDK data.

Verify both clients share the exact same version number first, then run via root shell:

```bash
SRC="/data/media/0/Android/data/com.miHoYo.GenshinImpact.vn/files"
DST="/data/media/0/Android/data/com.miHoYo.GenshinImpact/files"
GI_UID="$(stat -c %u /data/data/com.miHoYo.GenshinImpact)"

mkdir -p "$DST"
for item in AssetBundles AudioAssets VideoAssets BeyondLocal webres astrolabeNative ctable.dat data_revision res_revision res_revision_eternal silence_revision data_versions_persist res_versions_persist silence_data_versions_persist; do
  [ -e "$SRC/$item" ] && cp -a "$SRC/$item" "$DST/"
done

chown -R "${GI_UID}:1078" "$DST"
chmod -R 770 "$DST"
```

Do **not** copy account, SDK, login cache, or preference files (`UidInfo.txt`, `DownloadPref`, `shared_prefs`, etc.).

---

## Step 4: Start the Server and Connect

1. Start MongoDB, the UID-scoped `iptables` rule, and AstaPS in Termux:
   ```bash
   ~/start-genshin.sh
   ```
   Wait until you see:
   ```text
   [OK] Added iptables redirect for com.miHoYo.GenshinImpact (uid=..., tcp:8088 -> 127.0.0.1:8088)
   [OK] MongoDB listening on 127.0.0.1:27017
   [OK] AstaPS ready: HTTP http://127.0.0.1:8088 | UDP 127.0.0.1:22101
   ```
2. Launch **Genshin Impact Global**, open the **AnimeGamesProxy** floating menu, and set:

| Setting | Value |
|---|---|
| Server URL | `http://127.0.0.1:8088` |
| Proxy Enabled | `ON` |
| RSA Patch | `ON` |
| Bypass SSL Certificate Verify | `ON` |
| Fix Connection Timeout | `ON` |

3. Restart the game if prompted, then sign in with any username and password (accounts auto-create with full GM permissions).

---

## Step 5: Verify and Shut Down Cleanly

Check running services and the `iptables` rule at any time:

```bash
~/status-genshin.sh
```

Always stop the server cleanly before rebooting or closing Termux so MongoDB flushes cleanly:

```bash
~/stop-genshin.sh
```

This sends `stop` to AstaPS, stops `mongod`, and removes the UID-scoped `iptables` rule.

---

## Upgrading to a Newer Game Version

When a new AstaPS release drops:
1. Run `~/upgrade-genshin.sh` in Termux (automatically backs up MongoDB, downloads the latest server JAR + resources, recompiles the KCP patch for the new opcode, and restarts).
2. Update your `com.miHoYo.GenshinImpact` APK to the matching game version (and sync assets from your regional client if it is already on the same version).
3. Verify `com.miHoYo.GenshinImpact` is still checked in LSPosed Manager before launching.
