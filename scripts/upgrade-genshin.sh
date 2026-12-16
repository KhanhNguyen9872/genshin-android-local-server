#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail

# Safely upgrades AstaPS (grasscutter.jar + AstaPS-Resource) to the latest
# upstream release while preserving MongoDB save data and config.json.

export HOME="${HOME:-/data/data/com.termux/files/home}"
export PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"
export PATH="$PREFIX/bin:/system/bin:$PATH"
export LD_LIBRARY_PATH="$PREFIX/lib"
export TMPDIR="$PREFIX/tmp"

REPO_DIR="${REPO_DIR:-$HOME/genshin-android-local-server}"
REPO_URL="${REPO_URL:-https://github.com/KhanhNguyen9872/genshin-android-local-server.git}"

echo "[INFO] Step 1/3: Creating pre-upgrade backup..."
"$HOME/backup-genshin.sh"

echo "[INFO] Step 2/3: Updating helper repository and downloading latest server/resources..."
if [ -d "$REPO_DIR/.git" ]; then
  git -C "$REPO_DIR" pull --ff-only || echo "[WARN] Could not fast-forward $REPO_DIR; continuing with local copy."
else
  git clone --depth 1 "$REPO_URL" "$REPO_DIR"
fi

FORCE_UPDATE=1 bash "$REPO_DIR/install.sh"

echo "[INFO] Step 3/3: Starting upgraded server..."
"$HOME/start-genshin.sh"

echo ""
echo "[OK]   Upgrade complete. Make sure your Genshin Impact Global APK matches the new server version."
