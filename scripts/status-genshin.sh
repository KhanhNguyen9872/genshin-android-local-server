#!/data/data/com.termux/files/usr/bin/bash
export HOME="${HOME:-/data/data/com.termux/files/home}"
export PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"
export PATH="$PREFIX/bin:/system/bin:$PATH"
export LD_LIBRARY_PATH="$PREFIX/lib"

HTTP_PORT="${HTTP_PORT:-8088}"
MONGO_PORT="${MONGO_PORT:-27017}"

check_port() {
  local name="$1"
  local port="$2"
  if (echo > "/dev/tcp/127.0.0.1/${port}") >/dev/null 2>&1; then
    echo "[UP]   ${name} (127.0.0.1:${port})"
  else
    echo "[DOWN] ${name} (127.0.0.1:${port})"
  fi
}

check_port "MongoDB" "$MONGO_PORT"
check_port "AstaPS HTTP Dispatch" "$HTTP_PORT"

if tmux has-session -t genshin 2>/dev/null; then
  echo "[UP]   tmux session: genshin"
else
  echo "[DOWN] tmux session: genshin"
fi

if tmux has-session -t genshin-mongo 2>/dev/null; then
  echo "[UP]   tmux session: genshin-mongo"
else
  echo "[DOWN] tmux session: genshin-mongo"
fi

if command -v su >/dev/null 2>&1; then
  RULE=$(su -c "iptables -t nat -L OUTPUT -n -v 2>/dev/null | grep 'dpt:${HTTP_PORT}'" 2>/dev/null || true)
  if [ -n "$RULE" ]; then
    echo "[UP]   iptables NAT rule:"
    echo "       $RULE"
  else
    echo "[DOWN] iptables NAT rule for port ${HTTP_PORT}"
  fi
fi
