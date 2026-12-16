#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail

# Cold backup of MongoDB save data, AstaPS configuration, and helper scripts.
# Stops the server first if running so WiredTiger journals flush cleanly.

export HOME="${HOME:-/data/data/com.termux/files/home}"
export PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"
export PATH="$PREFIX/bin:/system/bin:$PATH"
export LD_LIBRARY_PATH="$PREFIX/lib"
export TMPDIR="$PREFIX/tmp"

STAMP="$(date +%Y%m%d-%H%M%S)"
OUT_DIR="${1:-$HOME/backups/backup-$STAMP}"
WAS_RUNNING=0

if (echo > /dev/tcp/127.0.0.1/27017) >/dev/null 2>&1 || (echo > /dev/tcp/127.0.0.1/8088) >/dev/null 2>&1; then
  WAS_RUNNING=1
  echo "[INFO] Stopping running server for a consistent WiredTiger backup..."
  "$HOME/stop-genshin.sh"
fi

mkdir -p "$OUT_DIR"

echo "[INFO] Archiving MongoDB data (/root/mongodb-data)..."
proot-distro login ubuntu --bind "$OUT_DIR:/backup" -- bash -euo pipefail -c '
  if [ ! -d /root/mongodb-data ]; then
    echo "[ERROR] /root/mongodb-data not found inside Ubuntu proot." >&2
    exit 1
  fi
  tar -czf /backup/mongodb-data.tar.gz -C /root mongodb-data
'

echo "[INFO] Archiving AstaPS configuration, patches, and scripts..."
ITEMS=""
for item in astaps/config.json astaps/patch_out astaps/data start-genshin.sh stop-genshin.sh status-genshin.sh give-artifacts.sh fix-statue.sh clean-trial-relics.sh backup-genshin.sh upgrade-genshin.sh; do
  if [ -e "$HOME/$item" ]; then
    ITEMS="$ITEMS $item"
  fi
done
if [ -n "$ITEMS" ]; then
  # shellcheck disable=SC2086
  tar -czf "$OUT_DIR/astaps-config.tar.gz" -C "$HOME" $ITEMS
fi

if [ -f "$HOME/astaps/grasscutter.jar" ]; then
  cp "$HOME/astaps/grasscutter.jar" "$OUT_DIR/grasscutter.jar.bak"
fi

echo "[OK]   Backup complete: $OUT_DIR"
ls -lh "$OUT_DIR"

if [ "$WAS_RUNNING" -eq 1 ]; then
  echo "[INFO] Note: server remains stopped. Run ~/start-genshin.sh when ready."
fi
