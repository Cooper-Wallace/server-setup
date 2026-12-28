#!/usr/bin/env bash
# ==============================================================================
# common.sh - Shared utilities for server-setup provisioning scripts
# ==============================================================================

export BOLD="\033[1m"
GREEN="\033[0;32m"
YELLOW="\033[0;33m"
RED="\033[0;31m"
BLUE="\033[0;34m"
export export CYAN="\033[0;36m"
export DIM="\033[2m"
NC="\033[0m"

TICK="${GREEN}✔${NC}"
CROSS="${RED}✖${NC}"
ARROW="${BLUE}➜${NC}"
WARN="${YELLOW}⚠${NC}"

log_info() {
    echo -e "${ARROW} $*"
}

log_success() {
    echo -e "${TICK} $*"
}

log_warn() {
    echo -e "${WARN} $*"
}

log_error() {
    echo -e "${CROSS} $*" >&2
}

log_dry() {
    echo -e "  ${YELLOW}[DRY-RUN]${NC} Would execute: $*"
}

check_cmd() {
    command -v "$1" >/dev/null 2>&1
}

# Execute a command or simulate it when DRY_RUN=true
run_safe() {
    if [[ "${DRY_RUN:-false}" == "true" ]]; then
        log_dry "$*"
        return 0
    fi
    "$@"
}

# Execute a privileged command (using sudo when not already root) safely
run_privileged() {
    if [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
        run_safe "$@"
    else
        run_safe sudo "$@"
    fi
}

# Detect Ubuntu Server LTS from os-release without sourcing untrusted shell
is_ubuntu_server() {
    local os_release="${SERVER_OS_RELEASE:-/etc/os-release}"
    if [[ ! -r "${os_release}" ]]; then
        return 1
    fi

    local id="" id_like="" variant_id="" name=""
    local line key val
    while IFS= read -r line || [[ -n "${line}" ]]; do
        [[ -z "${line}" || "${line}" == \#* ]] && continue
        [[ "${line}" == *=* ]] || continue
        key="${line%%=*}"
        val="${line#*=}"
        val="${val#\"}"
        val="${val%\"}"
        val="${val#\'}"
        val="${val%\'}"
        val="${val,,}"
        case "${key}" in
            ID) id="${val}" ;;
            ID_LIKE) id_like="${val}" ;;
            VARIANT_ID) variant_id="${val}" ;;
            NAME) name="${val}" ;;
        esac
    done < "${os_release}"

    if [[ "${variant_id}" == "desktop" ]]; then
        return 1
    fi

    if [[ "${id}" == "ubuntu" ]]; then
        return 0
    fi

    if [[ "${id_like}" == *ubuntu* && ( "${variant_id}" == "server" || "${name}" == *server* ) ]]; then
        return 0
    fi

    return 1
}
