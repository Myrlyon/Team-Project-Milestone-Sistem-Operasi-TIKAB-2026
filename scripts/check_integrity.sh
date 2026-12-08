#!/usr/bin/env bash
set -uo pipefail

BASE=/var/log/sys_baseline.sha256
FILES=(
    /etc/passwd
    /etc/shadow
    /etc/ssh/sshd_config
    /etc/ssh/sshd_config.d/00-hardening.conf
    /etc/nginx/nginx.conf
    /etc/nginx/conf.d/webapp.conf
    /etc/systemd/system/webapp.service
)

if [[ "$EUID" -ne 0 ]]; then
    echo "[ERROR] Run this check as root." >&2
    exit 2
fi

for file in "${FILES[@]}"; do
    if [[ ! -f "$file" ]]; then
        logger -p auth.alert "[SECURITY ALERT] Required integrity file is missing: $file"
        echo "[ERROR] Required integrity file is missing: $file" >&2
        exit 2
    fi
done

if [[ "${1:-}" == "--init" ]]; then
    if ! sha256sum "${FILES[@]}" > "$BASE"; then
        echo "[ERROR] Could not create integrity baseline." >&2
        exit 2
    fi
    chmod 0600 "$BASE"
    echo "[INFO] Baseline created: $BASE"
    exit 0
fi

if [[ ! -f "$BASE" ]]; then
    logger -p auth.err "[SECURITY] Integrity baseline is missing"
    echo "[ERROR] Baseline not initialized. Run: $0 --init" >&2
    exit 2
fi

if ! sha256sum --status -c "$BASE"; then
    logger -p auth.alert "[SECURITY ALERT] Configuration file changes detected"
    echo "TAMPERING DETECTED:"
    sha256sum -c "$BASE" 2>/dev/null | grep -v ': OK$' || true
    exit 1
fi

echo "[PASS] File integrity verified."
