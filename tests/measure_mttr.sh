#!/usr/bin/env bash
set -uo pipefail
UNIT="${1:-webapp.service}"
pid="$(systemctl show -p MainPID --value "$UNIT")"
[[ "$pid" != "0" ]] || { echo "[FAIL] $UNIT tidak berjalan"; exit 1; }

start="$(date +%s.%N)"
sudo kill -9 "$pid"
until curl -fsS --max-time 1 http://127.0.0.1/health >/dev/null 2>&1; do
  sleep 0.1
done
end="$(date +%s.%N)"

awk -v s="$start" -v e="$end" 'BEGIN { printf "MTTR: %.2f detik\n", e - s }'
echo "PID lama: $pid, PID baru: $(systemctl show -p MainPID --value "$UNIT")"