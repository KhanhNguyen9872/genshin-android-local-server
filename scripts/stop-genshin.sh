#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail

export HOME="${HOME:-/data/data/com.termux/files/home}"
export PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"
export PATH="$PREFIX/bin:/system/bin:$PATH"
export LD_LIBRARY_PATH="$PREFIX/lib"

TARGET_PKG="${TARGET_PKG:-com.miHoYo.GenshinImpact}"
HTTP_PORT="${HTTP_PORT:-8088}"

echo "[INFO] Stopping AstaPS gracefully..."
if tmux has-session -t genshin 2>/dev/null; then
  tmux send-keys -t genshin "stop" Enter 2>/dev/null || true
  sleep 4
  tmux kill-session -t genshin 2>/dev/null || true
fi

echo "[INFO] Stopping MongoDB..."
tmux kill-session -t genshin-mongo 2>/dev/null || true
pkill -f "mongod --dbpath" 2>/dev/null || true

if command -v su >/dev/null 2>&1; then
  su -c "
    GI_UID=\$(stat -c %u /data/data/${TARGET_PKG} 2>/dev/null || true)
    if [ -n \"\$GI_UID\" ]; then
      while iptables -t nat -C OUTPUT -m owner --uid-owner \"\$GI_UID\" -p tcp --dport ${HTTP_PORT} ! -d 127.0.0.1 -j REDIRECT --to-ports ${HTTP_PORT} 2>/dev/null; do
        iptables -t nat -D OUTPUT -m owner --uid-owner \"\$GI_UID\" -p tcp --dport ${HTTP_PORT} ! -d 127.0.0.1 -j REDIRECT --to-ports ${HTTP_PORT}
      done
      echo \"[OK] Removed iptables redirect for ${TARGET_PKG} (uid=\$GI_UID)\"
    fi
  " 2>/dev/null || true
fi

command -v termux-wake-unlock >/dev/null 2>&1 && termux-wake-unlock || true
echo "[OK] Local server stopped."
