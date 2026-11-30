#!/usr/bin/env bash
# One-shot check of the Bitaxe night profile: report via Telegram and,
# if the error rate is too high, raise night coreVoltage by 30 mV (max 1200).
set -euo pipefail

HOST="${BITAXE_HOST:-192.168.3.222}"
PROFILE="$HOME/HomeServer/bitaxe-profile.sh"
ENV_FILE="$HOME/telegram-data-hub/.env"
THRESHOLD=2.0
STEP=30
MAX_MV=1200

TOKEN=$(grep '^TELEGRAM_BOT_TOKEN=' "$ENV_FILE" | cut -d= -f2- | tr -d '"'"'"' \r')
CHAT_ID=$(grep '^TELEGRAM_ALLOWED_IDS=' "$ENV_FILE" | cut -d= -f2- | tr -d '"'"'"' \r' | cut -d, -f1)

send() { curl -fsS -m 15 "https://api.telegram.org/bot$TOKEN/sendMessage" \
  --data-urlencode "chat_id=$CHAT_ID" --data-urlencode "text=$1" >/dev/null; }

if ! INFO=$(curl -fsS -m 10 "http://$HOST/api/system/info"); then
  send "⛏️ Bitaxe check: miner $HOST non raggiungibile."
  exit 1
fi

read -r ERR HR TEMP VR FAN FREQ MV UP < <(python3 -c '
import json,sys; d=json.load(sys.stdin)
print(round(d["errorPercentage"],2), round(d["hashRate_10m"]), round(d["temp"],1), d["vrTemp"],
      round(d["fanspeed"]), d["frequency"], d["coreVoltage"], round(d["uptimeSeconds"]/3600,1))' <<<"$INFO")

CUR_MV=$(grep -oP '"frequency":500,"coreVoltage":\K[0-9]+' "$PROFILE")
STATS="Errori ${ERR}% · ${HR} GH/s · ASIC ${TEMP}°C · VR ${VR}°C · ventola ${FAN}% · ${FREQ}MHz/${MV}mV · uptime ${UP}h"

if python3 -c "import sys; sys.exit(0 if $ERR <= $THRESHOLD else 1)"; then
  send "⛏️ Bitaxe notte OK (soglia ${THRESHOLD}%).
$STATS"
else
  NEW_MV=$((CUR_MV + STEP))
  if (( NEW_MV > MAX_MV )); then
    send "⚠️ Bitaxe notte: errori ancora alti a ${CUR_MV}mV, già al limite ${MAX_MV}mV — serve intervento (abbassare frequenza).
$STATS"
  else
    sed -i "s/\"frequency\":500,\"coreVoltage\":${CUR_MV},/\"frequency\":500,\"coreVoltage\":${NEW_MV},/" "$PROFILE"
    send "⚠️ Bitaxe notte: errori sopra ${THRESHOLD}%. Tensione notturna alzata ${CUR_MV} → ${NEW_MV} mV (dalla prossima notte).
$STATS"
  fi
fi
