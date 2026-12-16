# Non-Rooted Device Setup Guide (LSPatch + Local Per-App VPN)

This guide covers running the standalone Genshin Impact local server on an unrooted `arm64-v8a` Android device.

The entire server stack (**Termux + Ubuntu proot + MongoDB 7.0 + OpenJDK 21 + AstaPS**) already runs 100% without root. On a non-rooted phone, root-only components are replaced as follows:

| Component | Root Method | Non-Root Replacement |
|---|---|---|
| Client Hooking | LSPosed | **AntiSplit-M** + **LSPatch (JingMatrix)** embedding AnimeGamesProxy v4.6 |
| Combo-Token Port `8088` Redirect | UID-scoped `iptables` | **sing-box for Android (SFA)** Per-App `VpnService` using `config/sing-box-noroot.json` |
| Phantom Process Killer | `su -c device_config` | Android 14+ Developer Options toggle (or one-time ADB command on Android 12-13) |

---

## Prerequisites

- Android `arm64-v8a` (`aarch64`) device with 12 GB+ RAM recommended
- Free storage: ~65 GB for game resources plus ~3 GB temporary space during APK patching
- **Termux** ([GitHub Releases](https://github.com/termux/termux-app/releases/latest) or F-Droid; do **not** use the deprecated Play Store build)
- **AntiSplit-M** ([GitHub Releases](https://github.com/AbdurazaaqMohammed/AntiSplit-M/releases/latest)) to merge `.xapk` / split APKs into a single `.apk`
- **LSPatch (JingMatrix fork)** ([JingMatrix/LSPatch](https://github.com/JingMatrix/LSPatch)) to embed AnimeGamesProxy into the APK (required for Android 14-16; the original archived LSPatch does not support newer Android versions)
- **AnimeGamesProxy** APK ([releases](https://github.com/Xuoos/AnimeGamesProxy/releases/latest))
- **sing-box for Android (SFA)** ([GitHub Releases](https://github.com/SagerNet/sing-box/releases/latest)) for Per-App `VpnService` port `8088` redirection
- **Genshin Impact Global** (`com.miHoYo.GenshinImpact`, `arm64-v8a`) matching the installed AstaPS server version (check the latest tag at [MeChen618/AstaPS/releases](https://github.com/MeChen618/AstaPS/releases/latest) and disable Play Store auto-updates)

---

## Step 1: Disable Android Phantom Process Killer (No Root)

To prevent Android from killing `mongod` or `java` while Genshin Impact is in the foreground:

- **Android 14 / 15 / 16:**
  1. Enable **Developer Options** (*Settings -> About phone -> tap Build number 7 times*).
  2. Go to *Settings -> System -> Developer Options*.
  3. Enable **Disable child process restrictions**.
- **Android 12 / 13 (one-time via PC USB ADB or Wireless Debugging / Shizuku):**
  ```bash
  adb shell "device_config set_sync_disabled_for_tests persistent"
  adb shell "device_config put activity_manager max_phantom_processes 2147483647"
  adb shell "settings put global settings_enable_monitor_phantom_procs false"
  ```
- Also set **Termux** battery usage to **Unrestricted** in *Settings -> Apps -> Termux -> Battery*.

---

## Step 2: Install the Local Server in Termux

Open **Termux** and run:

```bash
curl -fsSL https://raw.githubusercontent.com/KhanhNguyen9872/genshin-android-local-server/main/install.sh | bash
```

Because the device is not rooted, `install.sh` will print `[WARN] su not available` for the root-only steps and continue cleanly. All Termux, Ubuntu proot, MongoDB 7.0, AstaPS, and classpath patch steps run without root.

---

## Step 3: Patch Genshin Impact Global APK with LSPatch

1. Install **AnimeGamesProxy v4.6** on your phone (so LSPatch can select it as a module).
2. Obtain the Genshin Impact Global (`arm64-v8a`) package matching your server version. If it is distributed as an `.xapk` or split APK bundle, open **AntiSplit-M** and merge it into a single standalone `.apk`.
3. Open **LSPatch (JingMatrix)**:
   - Go to **Manage** -> tap `+` -> select the merged Genshin Impact `.apk`.
   - Choose **Local (Portable)** patch mode.
   - Select **Embed modules** and check **AnimeGamesProxy**.
   - Start patching and wait for signing to finish.
4. If the original unpatched `com.miHoYo.GenshinImpact` is already installed, uninstall it first (LSPatch uses a different signing key). Regional packages such as `com.miHoYo.GenshinImpact.vn` have a different package name and can remain installed untouched.
5. Install the patched `.apk`.

---

## Step 4: Download Game Resources (~62 GB)

On Android 14-16 without root, Scoped Storage blocks copying `/Android/data/` between packages. Download the game assets cleanly once:

1. Launch the patched **Genshin Impact Global**.
2. Open the **AnimeGamesProxy** floating menu and verify **Proxy Enabled = OFF**.
3. Let the game finish downloading its ~62 GB resource files to the title screen, then close the game.

---

## Step 5: Configure the Local Per-App VPN (Replaces `iptables`)

`AnimeGamesProxy v4.6` rewrites the port of `/combo/granter/login/v2/login` to `8088` without rewriting the resolved remote IP. Without root `iptables`, use Android's native `VpnService` via **sing-box for Android (SFA)** to intercept that single packet for `com.miHoYo.GenshinImpact` only:

1. Copy [config/sing-box-noroot.json](../config/sing-box-noroot.json) to your phone (or import it from `~/genshin-android-local-server/config/sing-box-noroot.json`).
2. Open **sing-box for Android (SFA)** -> **Profiles** -> **New Profile** -> import `sing-box-noroot.json`.
   - The profile uses `"include_package": ["com.miHoYo.GenshinImpact"]` so **only** Genshin Impact Global routes through the local TUN interface. All other apps (including regional Genshin clients) bypass it completely.
   - Any outbound TCP connection from `com.miHoYo.GenshinImpact` targeting port `8088` is redirected to `127.0.0.1:8088`. All other traffic goes `direct`.

---

## Step 6: Start the Server and Connect

1. In **Termux**, start MongoDB and AstaPS:
   ```bash
   ~/start-genshin.sh
   ```
   (The script will log `[WARN] su not found; skipping UID-scoped iptables redirect` and proceed normally.)
2. Open **sing-box for Android** and enable the `sing-box-noroot.json` profile.
3. Launch the patched **Genshin Impact Global**, tap the **AnimeGamesProxy** floating menu, and set:

| Setting | Value |
|---|---|
| Server URL | `http://127.0.0.1:8088` |
| Proxy Enabled | `ON` |
| RSA Patch | `ON` |
| Bypass SSL Certificate Verify | `ON` |
| Fix Connection Timeout | `ON` |

4. Restart the game if prompted, then sign in with any username and password.

---

## Limitations Compared to Root

- **Storage duplication:** On Android 14+, you cannot copy existing `/Android/data/` files from a regional client; the patched client must download its own resources once.
- **Updates:** Whenever a new game version releases, you must re-merge and re-patch the new APK with AntiSplit-M and LSPatch.
- **VPN slot:** Running the local redirect profile occupies Android's single active `VpnService` slot while playing.
- **Shutting down cleanly:** Always stop the server with `~/stop-genshin.sh` in Termux and disconnect the sing-box profile when finished playing.
