#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail

export HOME="${HOME:-/data/data/com.termux/files/home}"
export PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"
export SHELL="$PREFIX/bin/bash"
export PATH="$PREFIX/bin:/system/bin:$PATH"
export LD_LIBRARY_PATH="$PREFIX/lib"
export TMPDIR="$PREFIX/tmp"

SERVER_DIR="${SERVER_DIR:-$HOME/astaps}"
TARGET_PKG="${TARGET_PKG:-com.miHoYo.GenshinImpact}"
HTTP_PORT="${HTTP_PORT:-8088}"
GAME_PORT="${GAME_PORT:-22101}"
MONGO_PORT="${MONGO_PORT:-27017}"
JAVA_XMS="${JAVA_XMS:-512m}"
JAVA_XMX="${JAVA_XMX:-2048m}"

mkdir -p "$SERVER_DIR/logs"

command -v termux-wake-lock >/dev/null 2>&1 && termux-wake-lock || true

is_port_up() {
  local p="$1"
  (echo > "/dev/tcp/127.0.0.1/${p}") >/dev/null 2>&1 && return 0
  return 1
}

# Apply a UID-scoped iptables NAT redirect ONLY for the target Genshin package.
# Fixes AnimeGamesProxy v4.6 rewriting the port of /combo/granter/login/v2/login
# without rewriting the resolved remote IP. Other packages (including regional
# clients such as .vn) are never matched by this rule.
ensure_iptables() {
  if ! command -v su >/dev/null 2>&1; then
    echo "[WARN] su not found; skipping UID-scoped iptables redirect."
    return 0
  fi
  su -c "
    GI_UID=\$(stat -c %u /data/data/${TARGET_PKG} 2>/dev/null || true)
    if [ -z \"\$GI_UID\" ]; then
      echo \"[WARN] Package ${TARGET_PKG} not installed; skipping iptables rule.\"
      exit 0
    fi
    if ! iptables -t nat -C OUTPUT -m owner --uid-owner \"\$GI_UID\" -p tcp --dport ${HTTP_PORT} ! -d 127.0.0.1 -j REDIRECT --to-ports ${HTTP_PORT} 2>/dev/null; then
      iptables -t nat -A OUTPUT -m owner --uid-owner \"\$GI_UID\" -p tcp --dport ${HTTP_PORT} ! -d 127.0.0.1 -j REDIRECT --to-ports ${HTTP_PORT}
      echo \"[OK] Added iptables redirect for ${TARGET_PKG} (uid=\$GI_UID, tcp:${HTTP_PORT} -> 127.0.0.1:${HTTP_PORT})\"
    else
      echo \"[OK] iptables redirect active for ${TARGET_PKG} (uid=\$GI_UID, tcp:${HTTP_PORT} -> 127.0.0.1:${HTTP_PORT})\"
    fi
  " || echo "[WARN] Failed to apply iptables rule. Grant root access to Termux in KernelSU or Magisk."
}

ensure_iptables

# 1. Start MongoDB 7.0 inside Ubuntu proot in tmux session 'genshin-mongo'
if ! is_port_up "$MONGO_PORT"; then
  echo "[INFO] Starting MongoDB 7.0 on 127.0.0.1:${MONGO_PORT}..."
  tmux kill-session -t genshin-mongo 2>/dev/null || true
  tmux new-session -d -s genshin-mongo "$PREFIX/bin/bash -c 'export HOME=$HOME PREFIX=$PREFIX PATH=$PREFIX/bin:/system/bin LD_LIBRARY_PATH=$PREFIX/lib TMPDIR=$PREFIX/tmp; exec $PREFIX/bin/proot-distro login ubuntu -- bash -c \"mkdir -p /root/mongodb-data && exec mongod --dbpath /root/mongodb-data --bind_ip 127.0.0.1 --port ${MONGO_PORT} --wiredTigerCacheSizeGB 0.25 --logpath /root/mongod.log\"'"
  for i in $(seq 1 25); do
    sleep 1
    if is_port_up "$MONGO_PORT"; then
      echo "[OK] MongoDB listening on 127.0.0.1:${MONGO_PORT} (${i}s)"
      break
    fi
  done
  if ! is_port_up "$MONGO_PORT"; then
    echo "[ERROR] MongoDB failed to start within 25s."
    exit 1
  fi
else
  echo "[OK] MongoDB already running on 127.0.0.1:${MONGO_PORT}"
fi

# 2. Start AstaPS (Java 21) in tmux session 'genshin'
if is_port_up "$HTTP_PORT"; then
  echo "[OK] AstaPS already running on 127.0.0.1:${HTTP_PORT}"
  exit 0
fi

CLASSPATH="grasscutter.jar"
if [ -d "$SERVER_DIR/patch_out" ]; then
  CLASSPATH="patch_out:grasscutter.jar"
fi

echo "[INFO] Starting AstaPS (HTTP :${HTTP_PORT} / UDP :${GAME_PORT}, heap ${JAVA_XMS}-${JAVA_XMX})..."
tmux kill-session -t genshin 2>/dev/null || true
tmux new-session -d -s genshin "$PREFIX/bin/bash -c 'export HOME=$HOME PREFIX=$PREFIX PATH=$PREFIX/bin:/system/bin LD_LIBRARY_PATH=$PREFIX/lib TMPDIR=$PREFIX/tmp; cd $SERVER_DIR && exec $PREFIX/bin/java -Xms${JAVA_XMS} -Xmx${JAVA_XMX} -cp ${CLASSPATH} emu.grasscutter.Grasscutter 2>&1 | tee $SERVER_DIR/logs/server.log'"

echo "[INFO] Waiting for AstaPS to load game resources (typically 15-40s)..."
for i in $(seq 1 90); do
  sleep 1
  if is_port_up "$HTTP_PORT"; then
    echo "[OK] AstaPS ready: HTTP http://127.0.0.1:${HTTP_PORT} | UDP 127.0.0.1:${GAME_PORT} (${i}s)"
    echo "     Console: tmux attach -t genshin  |  Stop: ~/stop-genshin.sh"
    exit 0
  fi
done

echo "[ERROR] Timed out waiting for port ${HTTP_PORT}. Recent log lines:"
tail -n 30 "$SERVER_DIR/logs/server.log" 2>/dev/null || true
exit 1
