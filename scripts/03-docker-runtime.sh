#!/usr/bin/env bash
# ==============================================================================
# Stage 03: Install Docker CE + Compose v2 Plugin (Idempotent)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib/common.sh disable=SC1091
source "${SCRIPT_DIR}/lib/common.sh"

DRY_RUN="${DRY_RUN:-false}"
VERBOSE="${VERBOSE:-false}"
PROFILE="${PROFILE:-docker}"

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

log_info "Stage 03: Provisioning Docker CE + Compose v2 runtime..."

if [[ "${DRY_RUN}" == "false" ]] && check_cmd docker && docker compose version >/dev/null 2>&1; then
    log_success "Docker CE and Docker Compose v2 are already installed."
else
    KEYRINGS_DIR="/etc/apt/keyrings"
    DOCKER_GPG="${KEYRINGS_DIR}/docker.asc"
    DOCKER_LIST="/etc/apt/sources.list.d/docker.list"

    run_privileged env DEBIAN_FRONTEND=noninteractive apt-get update -qq
    run_privileged env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        ca-certificates curl gnupg

    run_privileged install -m 0755 -d "${KEYRINGS_DIR}"
    run_privileged curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o "${DOCKER_GPG}"
    run_privileged chmod a+r "${DOCKER_GPG}"

    if [[ "${DRY_RUN}" == "true" ]]; then
        log_dry "Write Docker APT repository to ${DOCKER_LIST}"
    else
        ARCH="$(dpkg --print-architecture)"
        # Read VERSION_CODENAME safely from os-release without sourcing
        CODENAME="$(awk -F= '/^VERSION_CODENAME=/{gsub(/"/, "", $2); print $2}' "${SERVER_OS_RELEASE:-/etc/os-release}")"
        if [[ -z "${CODENAME}" ]]; then
            log_error "Unable to determine Ubuntu VERSION_CODENAME from ${SERVER_OS_RELEASE:-/etc/os-release}."
            exit 1
        fi
        printf 'deb [arch=%s signed-by=%s] https://download.docker.com/linux/ubuntu %s stable\n' \
            "${ARCH}" "${DOCKER_GPG}" "${CODENAME}" | run_privileged tee "${DOCKER_LIST}" >/dev/null
    fi

    run_privileged env DEBIAN_FRONTEND=noninteractive apt-get update -qq
    run_privileged env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
    run_privileged systemctl enable --now docker
fi

TARGET_USER="${SUDO_USER:-${USER:-}}"
if [[ -n "${TARGET_USER}" && "${TARGET_USER}" != "root" ]]; then
    if [[ "${DRY_RUN}" == "true" ]]; then
        run_privileged usermod -aG docker "${TARGET_USER}"
    elif id -nG "${TARGET_USER}" 2>/dev/null | grep -qw docker; then
        log_info "User '${TARGET_USER}' is already in the 'docker' group."
    else
        run_privileged usermod -aG docker "${TARGET_USER}"
    fi
fi

log_success "Stage 03 complete: Docker runtime provisioned."
