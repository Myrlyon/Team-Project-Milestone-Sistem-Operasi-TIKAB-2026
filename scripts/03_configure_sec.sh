configure_firewall() {
    local os_id
    os_id="$(. /etc/os-release && echo "$ID")"
    case "$os_id" in
        ubuntu|debian)
            sudo env DEBIAN_FRONTEND=noninteractive apt-get install -y ufw
            sudo ufw default deny incoming
            sudo ufw default allow outgoing
            sudo ufw allow 22/tcp
            sudo ufw allow 80/tcp
            sudo ufw allow 443/tcp
            sudo ufw --force enable
            ;;
        rhel|rocky|almalinux|fedora)
            sudo dnf install -y firewalld
            sudo systemctl enable --now firewalld
            sudo firewall-cmd --permanent --zone=public --add-service=ssh
            sudo firewall-cmd --permanent --zone=public --add-service=http
            sudo firewall-cmd --permanent --zone=public --add-service=https
            sudo firewall-cmd --reload
            if command -v getenforce >/dev/null \
                && [[ "$(getenforce)" != "Disabled" ]]; then
                sudo setsebool -P httpd_can_network_connect 1
            fi
            ;;
        *)
            log_err "Distro ${os_id} is not supported!"
            return 1
            ;;
    esac
}

harden_cis() {
    local svc
    for svc in telnet.socket rsh.socket rexec.socket tftp.socket \
        avahi-daemon.service avahi-daemon.socket; do
        if systemctl is-enabled --quiet "$svc" 2>/dev/null \
            || systemctl is-active --quiet "$svc" 2>/dev/null; then
            sudo systemctl disable --now "$svc"
            log_ok "Service ${svc} disabled."
        else
            log_info "Service ${svc} is already disabled or not installed."
        fi
    done

    sudo chmod 0600 /etc/shadow /etc/gshadow
    sudo chmod 0644 /etc/passwd /etc/group
    sudo chmod 0440 /etc/sudoers
    log_ok "Sensitive file permissions applied."
}

harden_ssh() {
    local admin_user="${SUDO_USER:-$(id -un)}"
    local admin_home authorized_keys
    local dropin=/etc/ssh/sshd_config.d/00-hardening.conf
    local tmp backup ssh_service=sshd had_dropin=0

    if [[ -z "$admin_user" || "$admin_user" == root ]]; then
        log_err "Run deployment through a non-root sudo account before hardening SSH."
        return 1
    fi
    if [[ "${SSH_KEY_LOGIN_VERIFIED:-0}" != 1 ]]; then
        log_err "Verify key login from a second session, then set SSH_KEY_LOGIN_VERIFIED=1 in .env."
        return 1
    fi
    admin_home="$(getent passwd "$admin_user" | cut -d: -f6)"
    [[ -n "$admin_home" ]] || {
        log_err "Could not determine the home directory for ${admin_user}."
        return 1
    }
    authorized_keys="${admin_home}/.ssh/authorized_keys"
    if ! sudo test -s "$authorized_keys"; then
        log_err "No authorized SSH key found for ${admin_user}; refusing key-only SSH."
        return 1
    fi

    tmp="$(mktemp)"
    backup="$(mktemp)"
    cat > "$tmp" <<'CONF'
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin no
PubkeyAuthentication yes
AuthenticationMethods publickey
CONF

    sudo install -d -m 0755 /etc/ssh/sshd_config.d
    if sudo test -e "$dropin"; then
        sudo cp -p "$dropin" "$backup"
        had_dropin=1
    fi
    if ! sudo cmp -s "$tmp" "$dropin" 2>/dev/null; then
        sudo install -m 0644 "$tmp" "$dropin"
        if ! sudo sshd -t \
            || ! sudo sshd -T | grep -q '^passwordauthentication no$' \
            || ! sudo sshd -T | grep -q '^kbdinteractiveauthentication no$' \
            || ! sudo sshd -T | grep -q '^permitrootlogin no$' \
            || ! sudo sshd -T | grep -q '^authenticationmethods publickey$'; then
            if [[ "$had_dropin" -eq 1 ]]; then
                sudo install -m 0644 "$backup" "$dropin"
            else
                sudo rm -f "$dropin"
            fi
            rm -f "$tmp" "$backup"
            log_err "Invalid sshd configuration; the change was rolled back."
            return 1
        fi
        if ! systemctl list-unit-files --no-legend sshd.service \
            | grep -q '^sshd\.service'; then
            ssh_service=ssh
        fi
        if ! sudo systemctl reload "$ssh_service"; then
            if [[ "$had_dropin" -eq 1 ]]; then
                sudo install -m 0644 "$backup" "$dropin"
            else
                sudo rm -f "$dropin"
            fi
            sudo systemctl reload "$ssh_service" || true
            rm -f "$tmp" "$backup"
            log_err "Could not reload ${ssh_service}; the SSH change was rolled back."
            return 1
        fi
    fi
    rm -f "$tmp" "$backup"
    log_ok "SSH password authentication disabled; verify key login from a second session."
}

configure_security() {
    configure_firewall
    harden_cis
    harden_ssh
}
