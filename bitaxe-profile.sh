#!/usr/bin/env bash
# Switch Bitaxe (AxeOS) between quiet night profile and normal day profile.
# Usage: bitaxe-profile.sh night|day
set -euo pipefail

HOST="${BITAXE_HOST:-192.168.3.222}"

case "${1:-}" in
  night) BODY='{"frequency":500,"coreVoltage":1150,"temptarget":65,"autofanspeed":1,"minFanSpeed":25}' ;;
  day)   BODY='{"frequency":725,"coreVoltage":1250,"temptarget":60,"autofanspeed":1,"minFanSpeed":25}' ;;
  *) echo "usage: $0 night|day" >&2; exit 2 ;;
esac

for attempt in 1 2 3; do
  if curl -fsS -m 10 -X PATCH -H 'Content-Type: application/json' -d "$BODY" "http://$HOST/api/system" \
     && curl -fsS -m 10 -X POST "http://$HOST/api/system/restart" >/dev/null; then
    echo "$(date -Is) profile $1 applied to $HOST"
    exit 0
  fi
  sleep 30
done
echo "$(date -Is) failed to apply profile $1 to $HOST" >&2
exit 1
