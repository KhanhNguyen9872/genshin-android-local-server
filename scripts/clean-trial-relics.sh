#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail

export HOME="${HOME:-/data/data/com.termux/files/home}"
export PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"
export PATH="$PREFIX/bin:/system/bin:$PATH"
export LD_LIBRARY_PATH="$PREFIX/lib"
export TMPDIR="$PREFIX/tmp"

UID_TARGET="${1:-1}"
SERVER_DIR="${SERVER_DIR:-$HOME/astaps}"
MONGO_PORT="${MONGO_PORT:-27017}"
RELIC_JSON="$SERVER_DIR/resources/ExcelBinOutput/ReliquaryExcelConfigData.json"

if [ ! -f "$RELIC_JSON" ]; then
  echo "[ERROR] Cannot find $RELIC_JSON"
  exit 1
fi

if tmux has-session -t genshin 2>/dev/null; then
  echo "[INFO] Saving and disconnecting UID ${UID_TARGET} before cleaning MongoDB..."
  tmux send-keys -t genshin "kick @${UID_TARGET}" Enter
  sleep 3
fi

echo "[INFO] Removing non-standard Trial 5-star artifacts (appendPropDepotId != 501) for UID ${UID_TARGET}..."
proot-distro login ubuntu -- python3 - "$UID_TARGET" "$MONGO_PORT" "$RELIC_JSON" << 'PYEOF'
import json, socket, struct, sys

uid = int(sys.argv[1])
port = int(sys.argv[2])
relic_json = sys.argv[3]

with open(relic_json, 'r', encoding='utf-8') as f:
    rels = json.load(f)

trial_ids = sorted({
    r['id'] for r in rels
    if r.get('rankLevel') == 5 and r.get('appendPropDepotId') != 501
})

def bson_str(k, v):
    vb = v.encode() + b'\x00'
    return b'\x02' + k.encode() + b'\x00' + struct.pack('<I', len(vb)) + vb

def bson_int(k, v):
    return b'\x10' + k.encode() + b'\x00' + struct.pack('<i', v)

def bson_doc(body):
    return struct.pack('<I', len(body) + 5) + body + b'\x00'

def bson_int_arr(k, vals):
    body = b''.join(bson_int(str(i), v) for i, v in enumerate(vals))
    return b'\x04' + k.encode() + b'\x00' + bson_doc(body)

def bson_doc_arr(k, docs):
    body = b''.join(b'\x03' + str(i).encode() + b'\x00' + d for i, d in enumerate(docs))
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

def parse_n(raw):
    idx = raw.find(b'n\x00')
    if idx == -1:
        return 0
    t = raw[idx - 1]
    if t == 16:
        return struct.unpack('<i', raw[idx + 2:idx + 6])[0]
    return int(struct.unpack('<d', raw[idx + 2:idx + 10])[0])

s = socket.create_connection(('127.0.0.1', port), timeout=10)
deleted = 0
for i in range(0, len(trial_ids), 500):
    chunk = trial_ids[i:i + 500]
    q = bson_doc(bson_int('ownerId', uid) + b'\x03itemId\x00' + bson_doc(bson_int_arr('$in', chunk)))
    entry = bson_doc(b'\x03q\x00' + q + bson_int('limit', 0))
    res = mongo_cmd(s, 'grasscutter', bson_str('delete', 'items') + bson_doc_arr('deletes', [entry]))
    deleted += parse_n(res)
s.close()
print(f"[OK] Removed {deleted} non-standard Trial 5-star artifacts for UID {uid}. Official depot-501 artifacts preserved.")
PYEOF
