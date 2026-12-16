# Troubleshooting

## Login hangs or reports "Connection timed out"

**Symptom:** Server logs show `logged in as 10001`, then the game hangs and times out before entering the Celestia gate.

**Cause:** `AnimeGamesProxy v4.6` rewrites the port of `/combo/granter/login/v2/login` to `8088` while leaving the destination IP as a remote CloudFront address, causing outbound TCP SYN packets to port `8088` to drop.

**Fix:**
1. Verify Termux has root permission granted in KernelSU or Magisk.
2. Run `~/status-genshin.sh` and confirm the `iptables NAT rule` is `[UP]`.
3. Re-run `~/start-genshin.sh` to reapply the UID-scoped NAT rule.

---

## MongoDB crashes immediately with `MmapAligned() failed`

**Symptom:** `mongod` aborts on startup inside Ubuntu proot with `MmapAligned() failed - unable to allocate with tag`.

**Cause:** MongoDB 8.0 uses `tcmalloc-google`, which is incompatible with Android's 39-bit ARM64 virtual address space.

**Fix:** Remove MongoDB 8.0 and install MongoDB 7.0 (`jammy/mongodb-org/7.0`), which `install.sh` configures automatically.

---

## Cannot interact with Statues of the Seven

**Symptom:** Approaching any Statue of the Seven heals characters but never displays the interaction prompt.

**Cause:** Running `/quest forcefinish all` on an unpatched server adds hidden quest `303` (the global Statue talk quest) to `forcedFinishedQuests` in MongoDB.

**Fix:** Run:
```bash
~/fix-statue.sh 1
```
Then reconnect in-game. Ensure `~/astaps/patch_out/quests/main_quest_ids.txt` exists so future `/quest forcefinish all` calls exclude `303`.

---

## Artifact substat rolls are 2.5x higher than normal

**Symptom:** Upgrading certain 5-star artifacts adds `+19.4%` CRIT DMG or `+9.7%` CRIT Rate per roll.

**Cause:** `/give all` includes ~589 internal Trial/Event preset 5-star artifacts (`appendPropDepotId != 501`) mixed into the inventory.

**Fix:** Run:
```bash
~/clean-trial-relics.sh 1
```
This removes all non-standard Trial 5-star artifacts while preserving all official `depot 501` 5-star artifacts.

---

## Empty inventory or disconnect on login after adding thousands of items

**Symptom:** After generating tens of thousands of artifacts, reconnecting fails or displays an empty bag.

**Cause:** `kcp-highway` enforces a hard maximum of 255 KCP fragments (`349,860` bytes) per packet. Unpatched `PacketPlayerStoreNotify` sends the entire inventory in a single packet.

**Fix:** Verify `~/astaps/patch_out/emu/grasscutter/server/packet/send/PacketPlayerStoreNotify.class` exists and `~/start-genshin.sh` launches Java with `-cp patch_out:grasscutter.jar emu.grasscutter.Grasscutter`. On login, `~/astaps/logs/server.log` should show:
```text
PlayerStoreNotify chunked uid=1 initial=... overflow=... in N batches
```

---

## Background server stops while playing

**Symptom:** The game disconnects after a few minutes in the foreground.

**Fix:**
1. Set Termux battery usage to **Unrestricted** in Android Settings.
2. Disable Phantom Process Killer via `su` (or ADB):
   ```bash
   adb shell "device_config set_sync_disabled_for_tests persistent"
   adb shell "device_config put activity_manager max_phantom_processes 2147483647"
   adb shell "settings put global settings_enable_monitor_phantom_procs false"
   ```
3. Always use `~/stop-genshin.sh` instead of force-stopping Termux to prevent MongoDB journal corruption.

---

## Termux `tmux` or `proot-distro` fails with `Permission denied` (`libutf8proc.so.3` or similar)

**Symptom:** Running commands inside Termux or over Termux SSH fails with `Permission denied` when loading shared libraries or starting `proot-distro`.

**Cause:** Files or symlinks inside `/data/data/com.termux/files/` were previously created or modified using `su` / `adb shell su`, which stamps them with `u:object_r:system_data_file` instead of Termux's `app_data_file` SELinux context.

**Fix:** Read the correct SELinux context from `/data/data/com.termux/files/home` and restore it recursively via root shell:
```bash
su -c '
  CTX=$(ls -Zd /data/data/com.termux/files/home | awk "{print \$1}")
  UID_T=$(stat -c %u /data/data/com.termux/files/home)
  chown -h -R "${UID_T}:${UID_T}" /data/data/com.termux/files
  chcon -h -R "$CTX" /data/data/com.termux/files
'
```
Going forward, always run Termux operations as the Termux app user (locally or over Termux `sshd` on port `8022`), never via `adb shell su`.

---

## Windows: Official Genshin Impact account logged out after a crash while playing locally

**Symptom:** Windows crashed or rebooted while `play-local.ps1` was running, leaving the local Registry profile active.

**Fix:** Close `GenshinImpact.exe` and run:
```powershell
powershell -ExecutionPolicy Bypass -File C:\GenshinLocalServer\restore-official.ps1
```
This restores `HKCU\Software\miHoYo\Genshin Impact` from `profiles\official.reg` and resets the profile state to `official`.
