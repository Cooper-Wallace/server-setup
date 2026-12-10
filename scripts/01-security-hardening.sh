#!/usr/bin/env bash
# ==============================================================================
# Stage 01: Security Hardening (UFW, unattended-upgrades, fail2ban, sshd)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib/common.sh disable=SC1091
source "${SCRIPT_DIR}/lib/common.sh"

DRY_RUN="${DRY_RUN:-false}"
VERBOSE="${VERBOSE:-false}"
PROFILE="${PROFILE:-base}"

while [[ $# -gt 0 ]]; do
    case "$1" in
        -p|--profile)
            [[ $# -lt 2 ]] && { log_error "Option $1 requires a value."; exit 1; }
            PROFILE="$2"
            shift 2
            ;;
        --profile=*)
            PROFILE="${1#*=}"
            shift
            ;;
        -n|--dry-run)
            DRY_RUN=true
            shift
            ;;
        -v|--verbose)
            VERBOSE=true
            shift
            ;;
        -h|--help)
            echo "Usage: $(basename "$0") [--profile <base|docker>] [--dry-run|-n] [--verbose|-v]"
            exit 0
            ;;
        *)
            log_error "Unknown option: $1"
            exit 1
            ;;
    esac
done

export DRY_RUN VERBOSE PROFILE

log_info "Stage 01: Applying server security hardening..."

# 1. UFW Firewall (CRITICAL: always allow OpenSSH before enabling)
configure_ufw() {
    log_info "Configuring UFW firewall (allowing OpenSSH prior to enabling)..."
    if ! check_cmd ufw && [[ "${DRY_RUN}" != "true" ]]; then
        log_error "ufw is not installed. Run Stage 00 first."
        return 1
    fi

    run_privileged ufw default deny incoming
    run_privileged ufw default allow outgoing
    run_privileged ufw allow OpenSSH

    if [[ "${DRY_RUN}" == "true" ]]; then
        run_privileged ufw --force enable
    else
        if ufw status 2>/dev/null | grep -q "Status: active"; then
            log_success "UFW is already active with OpenSSH allowed."
        else
            run_privileged ufw --force enable
        fi
    fi
}

# 2. Unattended Upgrades for automatic security updates
configure_unattended_upgrades() {
    local auto_upgrades_file="/etc/apt/apt.conf.d/20auto-upgrades"
    log_info "Enabling unattended security upgrades..."

    if [[ "${DRY_RUN}" == "true" ]]; then
        log_dry "Write ${auto_upgrades_file} and enable unattended-upgrades.service"
        return 0
    fi

    run_privileged tee "${auto_upgrades_file}" >/dev/null <<'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
APT::Periodic::AutocleanInterval "7";
EOF
    run_privileged systemctl enable --now unattended-upgrades
}

# 3. Fail2ban SSH brute-force protection
configure_fail2ban() {
    local jail_dir="/etc/fail2ban/jail.d"
    local jail_file="${jail_dir}/sshd.local"
    log_info "Configuring fail2ban sshd jail..."

    if [[ "${DRY_RUN}" == "true" ]]; then
        log_dry "Write ${jail_file} and enable fail2ban.service"
        return 0
    fi

    run_privileged mkdir -p "${jail_dir}"
    run_privileged tee "${jail_file}" >/dev/null <<'EOF'
[sshd]
enabled = true
port = ssh
backend = systemd
maxretry = 5
findtime = 10m
bantime = 1h
EOF
    run_privileged systemctl enable --now fail2ban
    run_privileged systemctl reload-or-restart fail2ban
}

# 4. Safe SSH drop-in config (/etc/ssh/sshd_config.d/99-server-setup.conf)
has_authorized_keys() {
    local current_home="${HOME:-}"
    if [[ -n "${current_home}" && -s "${current_home}/.ssh/authorized_keys" ]]; then
        return 0
    fi
    if [[ -n "${SUDO_USER:-}" ]]; then
        local sudo_home
        sudo_home="$(getent passwd "${SUDO_USER}" | cut -d: -f6 || true)"
        if [[ -n "${sudo_home}" && -s "${sudo_home}/.ssh/authorized_keys" ]]; then
            return 0
        fi
    fi
    if [[ -s "/root/.ssh/authorized_keys" ]]; then
        return 0
    fi
    return 1
}

configure_sshd_dropin() {
    local dropin_dir="/etc/ssh/sshd_config.d"
    local dropin_file="${dropin_dir}/99-server-setup.conf"
    local password_auth="yes"

    if has_authorized_keys; then
        password_auth="no"
    else
        log_warn "No authorized_keys found; keeping PasswordAuthentication yes to prevent SSH lockout."
    fi

    log_info "Configuring SSH drop-in (${dropin_file})..."

    if [[ "${DRY_RUN}" == "true" ]]; then
        log_dry "Write ${dropin_file} (PubkeyAuthentication yes, PermitRootLogin prohibit-password, PasswordAuthentication ${password_auth}), validate with sshd -t, and reload ssh"
        return 0
    fi

    local backup_file=""
    if [[ -f "${dropin_file}" ]]; then
        backup_file="$(mktemp)"
        cp "${dropin_file}" "${backup_file}"
    fi

    run_privileged mkdir -p "${dropin_dir}"
    run_privileged tee "${dropin_file}" >/dev/null <<EOF
# Managed by server-setup (Stage 01)
PubkeyAuthentication yes
PermitRootLogin prohibit-password
PasswordAuthentication ${password_auth}
KbdInteractiveAuthentication no
PermitEmptyPasswords no
MaxAuthTries 4
X11Forwarding no
EOF

    if ! run_privileged sshd -t; then
        log_error "sshd -t validation failed! Rolling back ${dropin_file} to preserve SSH access."
        if [[ -n "${backup_file}" && -f "${backup_file}" ]]; then
            run_privileged cp "${backup_file}" "${dropin_file}"
            rm -f "${backup_file}"
        else
            run_privileged rm -f "${dropin_file}"
        fi
        return 1
    fi

    [[ -n "${backup_file}" ]] && rm -f "${backup_file}"

    if systemctl list-unit-files ssh.service >/dev/null 2>&1; then
        run_privileged systemctl reload ssh
    elif systemctl list-unit-files sshd.service >/dev/null 2>&1; then
        run_privileged systemctl reload sshd
    else
        log_warn "Could not detect ssh/sshd systemd service to reload; config validated via sshd -t."
    fi
}

configure_ufw
configure_unattended_upgrades
configure_fail2ban
configure_sshd_dropin

log_success "Stage 01 complete: security hardening applied."
