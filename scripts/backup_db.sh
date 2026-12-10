#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

BACKUP_DIR=/var/backups/db
PASS_FILE=/etc/webapp/backup.pass
DB_NAME=webapp_db
OUT="${BACKUP_DIR}/mariadb_backup_$(date +%Y%m%d-%H%M%S).sql.gpg"

install -d -m 0700 "$BACKUP_DIR"

mysqldump --single-transaction --routines "$DB_NAME" \
  | gpg --batch --yes --pinentry-mode loopback --symmetric --cipher-algo AES256 \
        --passphrase-file "$PASS_FILE" -o "$OUT" \
  || { rm -f "$OUT"; echo "[ERR] backup gagal" >&2; exit 1; }

ln -sf "$OUT" "${BACKUP_DIR}/mariadb_backup_latest.sql.gpg"
find "$BACKUP_DIR" -name 'mariadb_backup_2*.sql.gpg' -mtime +7 -delete
echo "[OK] Backup tersimpan: $OUT"