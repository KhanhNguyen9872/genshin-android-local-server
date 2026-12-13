#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail

export HOME="${HOME:-/data/data/com.termux/files/home}"
export PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"
export PATH="$PREFIX/bin:/system/bin:$PATH"
export LD_LIBRARY_PATH="$PREFIX/lib"
export TMPDIR="$PREFIX/tmp"

COUNT="${1:-5}"
UID_TARGET="${2:-1}"
SERVER_DIR="${SERVER_DIR:-$HOME/astaps}"
RELIC_JSON="$SERVER_DIR/resources/ExcelBinOutput/ReliquaryExcelConfigData.json"

if ! tmux has-session -t genshin 2>/dev/null; then
  echo "[ERROR] AstaPS tmux session 'genshin' is not running. Start ~/start-genshin.sh first."
  exit 1
fi

if [ ! -f "$RELIC_JSON" ]; then
  echo "[ERROR] Cannot find $RELIC_JSON"
  exit 1
fi

# Dynamically discover all standard 5-star 4-substat artifact pieces (appendPropDepotId == 501)
# from the currently installed game resources so this script works across any game version.
PIECE_IDS=$(proot-distro login ubuntu -- python3 - "$RELIC_JSON" << 'PYEOF'
import json, sys

with open(sys.argv[1], 'r', encoding='utf-8') as f:
    rels = json.load(f)

valid_main = {1000, 2000, 3000, 4000, 5000}
best = {}
for r in rels:
    sid = r.get('setId', 0)
    if sid < 14000 or sid == 15000:
        continue
    if r.get('rankLevel') != 5 or r.get('maxLevel') != 21:
        continue
    if r.get('appendPropDepotId') != 501 or r.get('mainPropDepotId') not in valid_main:
        continue
    et = r.get('equipType')
    ap = r.get('appendPropNum', 0)
    iid = r.get('id')
    prev = best.get((sid, et))
    if prev is None or ap > prev[0] or (ap == prev[0] and iid > prev[1]):
        best[(sid, et)] = (ap, iid)

by_set = {}
for (sid, et), (ap, iid) in sorted(best.items()):
    by_set.setdefault(sid, []).append(iid)

out = []
for sid in sorted(by_set):
    if len(by_set[sid]) == 5:
        out.extend(by_set[sid])

print(' '.join(str(x) for x in out))
PYEOF
)

read -r -a IDS <<< "$PIECE_IDS"
NUM_PIECES="${#IDS[@]}"
if (( NUM_PIECES == 0 )); then
  echo "[ERROR] No standard 5-star artifact pieces found in $RELIC_JSON."
  exit 1
fi

NUM_SETS=$(( NUM_PIECES / 5 ))
TOTAL=$(( NUM_PIECES * COUNT ))
STEP_SLEEP="0.08"
if (( COUNT >= 20 )); then
  STEP_SLEEP="0.22"
fi

echo "[INFO] Granting ${COUNT}x per slot across ${NUM_SETS} 5-star sets (${TOTAL} artifacts) to UID ${UID_TARGET}..."

# Sanctifying Essence (105003 = 10,000 EXP) and Sanctifying Unction (105002 = 2,500 EXP)
tmux send-keys -t genshin "give @${UID_TARGET} 105003 -n=9999" Enter
sleep 0.15
tmux send-keys -t genshin "give @${UID_TARGET} 105002 -n=9999" Enter
sleep 0.15

SENT=0
for iid in "${IDS[@]}"; do
  tmux send-keys -t genshin "give @${UID_TARGET} ${iid} -n=${COUNT}" Enter
  sleep "$STEP_SLEEP"
  SENT=$((SENT + 1))
  if (( SENT % 50 == 0 )); then
    echo "[INFO] Progress: ${SENT}/${NUM_PIECES} slots sent"
  fi
done

sleep 1
echo "[OK] Sent ${TOTAL} standard 5-star 4-substat Lv.0 artifacts and artifact EXP bottles to UID ${UID_TARGET}."
