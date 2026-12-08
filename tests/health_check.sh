#!/usr/bin/env bash
set -uo pipefail

PASS=0
FAIL=0
FULL=0
[[ "${1:-}" == "--full" ]] && FULL=1

check() {
    local name=$1
    shift
    if "$@" >/dev/null 2>&1; then
        echo "[PASS] $name"
        PASS=$((PASS + 1))
    else
        echo "[FAIL] $name"
        FAIL=$((FAIL + 1))
        if ! logger -t webapp-health -p daemon.err -- "FAIL: $name"; then
            echo "[ERROR] Failed to record health-check failure in syslog." >&2
        fi
    fi
}

db_not_public() {
    ss -H -ltn | awk '
        $4 ~ /:3306$/ {
            found = 1
            if ($4 != "127.0.0.1:3306") bad = 1
        }
        END { exit !(found && !bad) }
    '
}

runs_as_webapp() {
    local pid user
    pid="$(systemctl show -p MainPID --value webapp.service)" || return 1
    [[ "$pid" != 0 ]] || return 1
    user="$(ps -o user= -p "$pid" | tr -d ' ')" || return 1
    [[ "$user" == webapp ]]
}

mariadb_alive() {
    if command -v mariadb-admin >/dev/null; then
        sudo mariadb-admin ping --silent
    elif command -v mysqladmin >/dev/null; then
        sudo mysqladmin ping --silent
    else
        return 1
    fi
}

swap_ok() {
    local used
    used="$(free -m | awk '/^Swap:/ {print $3}')" || return 1
    [[ "${used:-0}" =~ ^[0-9]+$ ]] && (( used < 500 ))
}

disk_ok() {
    local used
    used="$(df --output=pcent / | tail -n 1 | tr -dc '0-9')" || return 1
    [[ "${used:-100}" =~ ^[0-9]+$ ]] && (( used < 90 ))
}

integrity_ok() {
    sudo /usr/local/bin/check_integrity.sh
}

load_test() {
    local i
    for ((i = 1; i <= 50; i++)); do
        curl -fsS --max-time 5 http://127.0.0.1/ >/dev/null || return 1
    done
}

check "nginx active" systemctl is-active --quiet nginx
check "mariadb active" systemctl is-active --quiet mariadb
check "webapp active" systemctl is-active --quiet webapp.service
check "MariaDB responding" mariadb_alive
check "Gateway /health = 200" curl -fsS --max-time 5 http://127.0.0.1/health
check "DB bound only to 127.0.0.1" db_not_public
check "app runs as webapp" runs_as_webapp
check "swap usage < 500 MB" swap_ok
check "disk usage / < 90%" disk_ok
check "file integrity OK" integrity_ok
if (( FULL )); then
    check "50 requests succeed" load_test
fi

echo "Result: ${PASS} passed, ${FAIL} failed"
[[ "$FAIL" -eq 0 ]]
