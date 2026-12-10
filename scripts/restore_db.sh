#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

BACKUP="${1:-/var/backups/db/mariadb_backup_latest.sql.gpg}"
PASS_FILE=/etc/webapp/backup.pass
TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT

echo "[1/4] Hentikan ingress"
systemctl stop nginx

echo "[2/4] Dekripsi arsip"
gpg --batch --pinentry-mode loopback --passphrase-file "$PASS_FILE" \
    --decrypt "$BACKUP" > "$TMP"

echo "[3/4] Restore ke database"
mysql webapp_db < "$TMP"

echo "[4/4] Verifikasi data lalu nyalakan gateway"
"$(dirname "$0")/../tests/verify_db_records.sh"
systemctl start nginx