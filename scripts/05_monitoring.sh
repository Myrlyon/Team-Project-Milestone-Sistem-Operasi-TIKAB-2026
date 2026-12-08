install_monitoring() {
    local changed=0 src dst

    if ! sudo cmp -s "${SCRIPT_DIR}/scripts/check_integrity.sh" \
        /usr/local/bin/check_integrity.sh; then
        sudo install -m 0750 "${SCRIPT_DIR}/scripts/check_integrity.sh" \
            /usr/local/bin/check_integrity.sh
    else
        sudo chmod 0750 /usr/local/bin/check_integrity.sh
    fi
    if ! sudo cmp -s "${SCRIPT_DIR}/tests/health_check.sh" \
        /usr/local/bin/webapp-health-check; then
        sudo install -m 0750 "${SCRIPT_DIR}/tests/health_check.sh" \
            /usr/local/bin/webapp-health-check
    else
        sudo chmod 0750 /usr/local/bin/webapp-health-check
    fi

    sudo install -d -m 0755 /etc/logrotate.d /etc/systemd/journald.conf.d
    if ! sudo cmp -s "${SCRIPT_DIR}/configs/logrotate-webapp" \
        /etc/logrotate.d/webapp; then
        sudo install -m 0644 "${SCRIPT_DIR}/configs/logrotate-webapp" \
            /etc/logrotate.d/webapp
    fi
    if ! sudo cmp -s "${SCRIPT_DIR}/configs/journald-limit.conf" \
        /etc/systemd/journald.conf.d/99-limit.conf; then
        sudo install -m 0644 "${SCRIPT_DIR}/configs/journald-limit.conf" \
            /etc/systemd/journald.conf.d/99-limit.conf
        sudo systemctl restart systemd-journald
    fi

    for src in integrity-check.service integrity-check.timer \
        webapp-health.service webapp-health.timer; do
        dst="/etc/systemd/system/${src}"
        if ! sudo cmp -s "${SCRIPT_DIR}/systemd/${src}" "$dst"; then
            sudo install -m 0644 "${SCRIPT_DIR}/systemd/${src}" "$dst"
            changed=1
        fi
    done
    if [[ "$changed" -eq 1 ]]; then
        sudo systemctl daemon-reload
    fi
    sudo systemctl enable --now integrity-check.timer webapp-health.timer
}
