#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail

export PATH="/data/data/com.termux/files/usr/bin:/system/bin:$PATH"
export LD_LIBRARY_PATH="/data/data/com.termux/files/usr/lib"

COUNT="${1:-5}"
UID_TARGET="${2:-1}"

# All 47 standard 5-star, 4-substat starter artifact sets (appendPropDepotId = 501).
# Slots per prefix: 544 (Flower), 524 (Plume), 554 (Sands), 514 (Goblet), 534 (Circlet).
PREFIXES=(
  71 72 73 74
  75 76 77 78 79 80 81 82
  88 89 90 91 92 93 94 95 96 97 98
  20 21 27 28 29 30 31 32 33 34 35 36 37 38 39 40 41 42 43 44 45 46 47 48
)

if ! tmux has-session -t genshin 2>/dev/null; then
  echo "[ERROR] AstaPS tmux session 'genshin' is not running. Start ~/start-genshin.sh first."
  exit 1
fi

TOTAL=$(( ${#PREFIXES[@]} * 5 * COUNT ))
STEP_SLEEP="0.08"
if (( COUNT >= 20 )); then
  STEP_SLEEP="0.22"
fi

echo "[INFO] Granting ${COUNT}x per slot across ${#PREFIXES[@]} 5-star sets (${TOTAL} artifacts) to UID ${UID_TARGET}..."

# Sanctifying Essence (105003 = 10,000 EXP) and Sanctifying Unction (105002 = 2,500 EXP)
tmux send-keys -t genshin "give @${UID_TARGET} 105003 -n=9999" Enter
sleep 0.15
tmux send-keys -t genshin "give @${UID_TARGET} 105002 -n=9999" Enter
sleep 0.15

DONE_SETS=0
for p in "${PREFIXES[@]}"; do
  for slot in 544 524 554 514 534; do
    tmux send-keys -t genshin "give @${UID_TARGET} ${p}${slot} -n=${COUNT}" Enter
    sleep "$STEP_SLEEP"
  done
  DONE_SETS=$((DONE_SETS + 1))
  if (( DONE_SETS % 10 == 0 )); then
    echo "[INFO] Progress: ${DONE_SETS}/${#PREFIXES[@]} sets sent"
  fi
done

sleep 1
echo "[OK] Sent ${TOTAL} standard 5-star 4-substat Lv.0 artifacts and artifact EXP bottles to UID ${UID_TARGET}."
