#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail

# Standalone installer for Genshin Impact Local Server on Android (Termux).
# Stack: Termux OpenJDK 21 + Ubuntu proot + MongoDB 7.0 + AstaPS / Grasscutter.

REPO_URL="${REPO_URL:-https://github.com/KhanhNguyen9872/genshin-android-local-server.git}"
REPO_DIR="${REPO_DIR:-$HOME/genshin-android-local-server}"
SERVER_DIR="${SERVER_DIR:-$HOME/astaps}"
ASTAPS_API="${ASTAPS_API:-https://api.github.com/repos/MeChen618/AstaPS/releases/latest}"
ASTAPS_JAR_URL="${ASTAPS_JAR_URL:-}"
ASTAPS_RES_URL="${ASTAPS_RES_URL:-https://github.com/MeChen618/AstaPS-Resource/archive/refs/heads/main.zip}"

log()  { printf "[INFO] %s\n" "$*"; }
ok()   { printf "[OK]   %s\n" "$*"; }
warn() { printf "[WARN] %s\n" "$*"; }
die()  { printf "[ERROR] %s\n" "$*" >&2; exit 1; }

if [ -z "${PREFIX:-}" ] || [ ! -d "/data/data/com.termux" ]; then
  die "This installer must be run inside Termux on Android."
fi

ARCH="$(uname -m)"
if [ "$ARCH" != "aarch64" ]; then
  die "Unsupported architecture: ${ARCH}. This installer requires arm64-v8a (aarch64)."
fi

export HOME="${HOME:-/data/data/com.termux/files/home}"
export SHELL="$PREFIX/bin/bash"
export PATH="$PREFIX/bin:/system/bin:$PATH"
export LD_LIBRARY_PATH="$PREFIX/lib"
export TMPDIR="$PREFIX/tmp"
mkdir -p "$TMPDIR"

log "Step 1/7: Installing Termux packages (openjdk-21, proot-distro, tmux, unzip, curl, git)..."
pkg update -y
pkg install -y openjdk-21 proot-distro tmux unzip curl git
ok "Termux packages installed."

# Locate or clone repository files (supports both curl|bash and local clone execution)
SCRIPT_DIR=""
if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "${BASH_SOURCE[0]}" ]; then
  CANDIDATE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  if [ -f "$CANDIDATE/config/config.template.json" ] && [ -f "$CANDIDATE/scripts/start-genshin.sh" ]; then
    SCRIPT_DIR="$CANDIDATE"
  fi
fi

if [ -z "$SCRIPT_DIR" ]; then
  if [ -d "$REPO_DIR/.git" ]; then
    log "Updating existing repository at $REPO_DIR..."
    git -C "$REPO_DIR" pull --ff-only || warn "Could not fast-forward $REPO_DIR; using local copy."
  else
    log "Cloning helper repository to $REPO_DIR..."
    git clone --depth 1 "$REPO_URL" "$REPO_DIR"
  fi
  SCRIPT_DIR="$REPO_DIR"
fi

log "Step 2/7: Disabling Android Phantom Process Killer (requires root)..."
if command -v su >/dev/null 2>&1; then
  su -c '
    device_config set_sync_disabled_for_tests persistent 2>/dev/null || true
    device_config put activity_manager max_phantom_processes 2147483647 2>/dev/null || true
    settings put global settings_enable_monitor_phantom_procs false 2>/dev/null || true
  ' && ok "Phantom Process Killer disabled." || warn "Could not disable Phantom Process Killer via su."
else
  warn "su not available; disable Phantom Process Killer manually via ADB if Android kills background processes."
fi

log "Step 3/7: Setting up Ubuntu proot and MongoDB 7.0 (ARM64 safe)..."
if ! proot-distro list 2>/dev/null | grep -qE "ubuntu.*installed"; then
  proot-distro install ubuntu
fi

proot-distro login ubuntu -- bash -euo pipefail -c '
  if command -v mongod >/dev/null 2>&1 && mongod --version | grep -q "db version v7\.0\."; then
    echo "[OK]   MongoDB 7.0 already installed inside Ubuntu proot."
    exit 0
  fi
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -y
  apt-get install -y ca-certificates curl gnupg python3
  mkdir -p /usr/share/keyrings
  curl -fsSL https://www.mongodb.org/static/pgp/server-7.0.asc \
    | gpg --dearmor --yes -o /usr/share/keyrings/mongodb-server-7.0.gpg
  echo "deb [ arch=arm64 signed-by=/usr/share/keyrings/mongodb-server-7.0.gpg ] https://repo.mongodb.org/apt/ubuntu jammy/mongodb-org/7.0 multiverse" \
    > /etc/apt/sources.list.d/mongodb-org-7.0.list
  apt-get update -y
  apt-get install -y mongodb-org-server
  mkdir -p /root/mongodb-data
  mongod --version | head -n 1
'
ok "MongoDB 7.0 ready inside Ubuntu proot."

log "Step 4/7: Installing AstaPS server binary (grasscutter.jar)..."
mkdir -p "$SERVER_DIR/logs" "$SERVER_DIR/patch_out"

if [ -n "${ASTAPS_JAR:-}" ] && [ -f "$ASTAPS_JAR" ]; then
  cp "$ASTAPS_JAR" "$SERVER_DIR/grasscutter.jar"
  ok "Copied local grasscutter.jar from $ASTAPS_JAR."
elif [ ! -f "$SERVER_DIR/grasscutter.jar" ] || [ "${FORCE_UPDATE:-0}" = "1" ]; then
  if [ -n "$ASTAPS_JAR_URL" ]; then
    JAR_URL="$ASTAPS_JAR_URL"
  else
    JAR_URL="$(curl -fsSL "$ASTAPS_API" 2>/dev/null | grep -oE 'https://[^"]+\.jar' | head -n 1 || true)"
  fi
  if [ -z "$JAR_URL" ]; then
    die "Could not resolve latest server JAR URL from $ASTAPS_API. Provide ASTAPS_JAR or ASTAPS_JAR_URL."
  fi
  log "Downloading $JAR_URL..."
  curl -fL --retry 3 -o "$SERVER_DIR/grasscutter.jar.tmp" "$JAR_URL"
  mv "$SERVER_DIR/grasscutter.jar.tmp" "$SERVER_DIR/grasscutter.jar"
  ok "Downloaded grasscutter.jar."
else
  ok "grasscutter.jar already present (set FORCE_UPDATE=1 to re-download)."
fi

log "Step 5/7: Installing game server resources (~500 MB download)..."
if [ ! -d "$SERVER_DIR/resources/ExcelBinOutput" ] || [ "${FORCE_UPDATE:-0}" = "1" ]; then
  RES_ZIP="$SERVER_DIR/AstaPS-Resource.zip"
  if [ -n "${ASTAPS_RES_ZIP:-}" ] && [ -f "$ASTAPS_RES_ZIP" ]; then
    cp "$ASTAPS_RES_ZIP" "$RES_ZIP"
  else
    log "Downloading $ASTAPS_RES_URL..."
    curl -fL --retry 3 -o "${RES_ZIP}.tmp" "$ASTAPS_RES_URL"
    mv "${RES_ZIP}.tmp" "$RES_ZIP"
  fi
  rm -rf "$SERVER_DIR/resources" "$SERVER_DIR/_res_extract"
  mkdir -p "$SERVER_DIR/_res_extract"
  unzip -q "$RES_ZIP" -d "$SERVER_DIR/_res_extract"
  INNER_DIR="$(find "$SERVER_DIR/_res_extract" -mindepth 1 -maxdepth 1 -type d | head -n 1)"
  mv "$INNER_DIR" "$SERVER_DIR/resources"
  rm -rf "$SERVER_DIR/_res_extract" "$RES_ZIP"
  ok "Extracted game resources to $SERVER_DIR/resources."
else
  ok "Resources already present at $SERVER_DIR/resources."
fi

log "Step 6/7: Building optional runtime patches (KCP inventory chunking + Statue quest 303 fix)..."
rm -rf "$SERVER_DIR/patch_out"
mkdir -p "$SERVER_DIR/patch_out"
if [ "${FORCE_UPDATE:-0}" = "1" ]; then
  rm -rf "$SERVER_DIR/cache"
fi

if javac -cp "$SERVER_DIR/grasscutter.jar" \
  -d "$SERVER_DIR/patch_out" \
  "$SCRIPT_DIR/patches/emu/grasscutter/server/packet/send/PacketPlayerStoreNotify.java" 2>/dev/null; then
  ok "Compiled KCP-safe PacketPlayerStoreNotify override."
else
  warn "Skipped PacketPlayerStoreNotify patch (server JAR version uses a different PacketPlayerStoreNotify signature)."
fi

(
  cd "$TMPDIR"
  rm -rf _qpatch
  mkdir -p _qpatch
  cd _qpatch
  if jar xf "$SERVER_DIR/grasscutter.jar" quests/main_quest_ids.txt 2>/dev/null && [ -f quests/main_quest_ids.txt ]; then
    mkdir -p "$SERVER_DIR/patch_out/quests"
    grep -vx "303" quests/main_quest_ids.txt > "$SERVER_DIR/patch_out/quests/main_quest_ids.txt"
  fi
  rm -rf "$TMPDIR/_qpatch"
)
ok "Runtime classpath patches compiled into $SERVER_DIR/patch_out."

log "Step 7/7: Installing configuration and helper scripts..."
if [ ! -f "$SERVER_DIR/config.json" ]; then
  cp "$SCRIPT_DIR/config/config.template.json" "$SERVER_DIR/config.json"
  ok "Created $SERVER_DIR/config.json."
else
  ok "Preserved existing $SERVER_DIR/config.json."
fi

for s in start-genshin.sh stop-genshin.sh status-genshin.sh give-artifacts.sh fix-statue.sh clean-trial-relics.sh backup-genshin.sh upgrade-genshin.sh; do
  cp "$SCRIPT_DIR/scripts/$s" "$HOME/$s"
  chmod 755 "$HOME/$s"
done
ok "Helper scripts installed in $HOME/."

cat << 'EOF'

========================================================================
Installation Complete
========================================================================

Next steps on your Android device:
  1. Install Genshin Impact Global (com.miHoYo.GenshinImpact) matching
     your installed server version.
  2. Install AnimeGamesProxy and enable it ONLY for
     com.miHoYo.GenshinImpact (LSPosed on Root, or LSPatch on No-Root).
  3. Grant root permission to Termux in KernelSU or Magisk (required
     for the UID-scoped iptables redirect rule).
  4. Start the local server in Termux:
       ~/start-genshin.sh
  5. Open Genshin Impact Global, open the AnimeGamesProxy floating menu,
     and configure:
       - Server URL:        http://127.0.0.1:8088
       - Proxy Enabled:     ON
       - RSA Patch:         ON
       - Bypass SSL Verify: ON
  6. Log in with any username and password (accounts auto-create with
     full GM permissions).

Management commands:
  ~/start-genshin.sh        Start MongoDB, iptables rule, and AstaPS
  ~/stop-genshin.sh         Gracefully save, stop server, and clean rule
  ~/status-genshin.sh       Check ports, tmux sessions, and NAT rule
  tmux attach -t genshin    Attach to the live AstaPS console (Ctrl+B D to detach)

EOF
