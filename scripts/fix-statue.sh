#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail

export HOME="${HOME:-/data/data/com.termux/files/home}"
export PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"
export PATH="$PREFIX/bin:/system/bin:$PATH"
export LD_LIBRARY_PATH="$PREFIX/lib"
export TMPDIR="$PREFIX/tmp"

UID_TARGET="${1:-1}"
MONGO_PORT="${MONGO_PORT:-27017}"

if tmux has-session -t genshin 2>/dev/null; then
  echo "[INFO] Saving and disconnecting UID ${UID_TARGET} before editing MongoDB..."
  tmux send-keys -t genshin "kick @${UID_TARGET}" Enter
  sleep 2
fi

echo "[INFO] Removing hidden Statue of the Seven quest 303 from forcedFinishedQuests..."
proot-distro login ubuntu -- python3 - "$UID_TARGET" "$MONGO_PORT" << 'PYEOF'
import socket, struct, sys

uid = int(sys.argv[1])
port = int(sys.argv[2])

def bson_str(k, v):
    vb = v.encode() + b'\x00'
    return b'\x02' + k.encode() + b'\x00' + struct.pack('<I', len(vb)) + vb

def bson_int(k, v):
    return b'\x10' + k.encode() + b'\x00' + struct.pack('<i', v)

def bson_doc(body):
    return struct.pack('<I', len(body) + 5) + body + b'\x00'

def bson_arr(k, items):
    body = b''.join(b'\x03' + str(i).encode() + b'\x00' + it for i, it in enumerate(items))
    return b'\x04' + k.encode() + b'\x00' + bson_doc(body)

def mongo_cmd(sock, db, body):
    doc = bson_doc(body + bson_str('$db', db))
    payload = struct.pack('<IB', 0, 0) + doc
    hdr = struct.pack('<IIII', 16 + len(payload), 1, 0, 2013)
    sock.sendall(hdr + payload)
    rhdr = sock.recv(16)
    rlen = struct.unpack('<I', rhdr[:4])[0]
    buf = b''
    while len(buf) < rlen - 16:
        buf += sock.recv(65536)
    return buf[5:]

s = socket.create_connection(('127.0.0.1', port), timeout=5)
upd = bson_doc(
    b'\x03q\x00' + bson_doc(bson_int('_id', uid)) +
    b'\x03u\x00' + bson_doc(b'\x03$pull\x00' + bson_doc(bson_int('forcedFinishedQuests', 303)))
)
res = mongo_cmd(s, 'grasscutter', bson_str('update', 'players') + bson_arr('updates', [upd]))
s.close()
if b'nModified' in res:
    print(f"[OK] Removed quest 303 from forcedFinishedQuests for UID {uid}. Reconnect to restore Statue interactions.")
else:
    print("[ERROR] Unexpected MongoDB response:", res)
    sys.exit(1)
PYEOF
