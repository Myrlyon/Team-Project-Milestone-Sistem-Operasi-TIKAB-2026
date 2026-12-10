#!/usr/bin/env bash
set -Eeuo pipefail
TABLE="${VERIFY_TABLE:-CHANGE_ME}"
count="$(mysql -N -B webapp_db -e "SELECT COUNT(*) FROM ${TABLE};")"
if [[ "$count" -gt 0 ]]; then
  echo "[PASS] ${TABLE}: ${count} baris"
else
  echo "[FAIL] ${TABLE} kosong" >&2; exit 1
fi