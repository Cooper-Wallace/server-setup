#!/usr/bin/env bash
# ==============================================================================
# bootstrap.sh - Master Orchestrator for server-setup (Headless Ubuntu Server)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib/common.sh disable=SC1091
source "${SCRIPT_DIR}/scripts/lib/common.sh"

DRY_RUN=false
VERBOSE=false
TARGET_STAGE=""
PROFILE="base"

print_usage() {
    echo -e "${BOLD}Usage:${NC} ./bootstrap.sh [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  -p, --profile <base|docker>  Provisioning profile (default: base)"
    echo "  -n, --dry-run                Simulate execution without modifying the host"
    echo "  -v, --verbose                Enable verbose command output"
    echo "  -s, --stage <00-03>          Run only a specific stage (00, 01, 02, or 03)"
    echo "  -h, --help                   Show this help message"
    echo ""
    echo "Stages:"
    echo "  00 : Install core headless server APT packages (scripts/00-base-packages.sh)"
    echo "  01 : Apply UFW, unattended-upgrades, fail2ban & SSH hardening (scripts/01-security-hardening.sh)"
    echo "  02 : Deploy minimal headless shell dotfiles (scripts/02-shell-dotfiles.sh)"
    echo "  03 : Install Docker CE + Compose v2 plugin (scripts/03-docker-runtime.sh; docker profile or --stage 03)"
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        -p|--profile)
            if [[ $# -lt 2 ]]; then
                log_error "Option $1 requires a profile argument (<base|docker>)."
                exit 1
            fi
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
        -s|--stage)
            if [[ $# -lt 2 ]]; then
                log_error "Option $1 requires a stage ID argument (<00-03>)."
                exit 1
            fi
            TARGET_STAGE="$2"
            shift 2
            ;;
        --stage=*)
            TARGET_STAGE="${1#*=}"
            shift
            ;;
        -h|--help)
            print_usage
            exit 0
            ;;
        *)
            log_error "Unknown option: $1"
            print_usage
            exit 1
            ;;
    esac
done

case "${PROFILE}" in
    base|docker)
        ;;
    *)
        log_error "Invalid profile: '${PROFILE}'. Expected 'base' or 'docker'."
        exit 1
        ;;
esac

if [[ -n "${TARGET_STAGE}" ]]; then
    case "${TARGET_STAGE}" in
        00|01|02|03)
            ;;
        *)
            log_error "Invalid stage: '${TARGET_STAGE}'. Expected one of: 00, 01, 02, 03."
            exit 1
            ;;
    esac
fi

export DRY_RUN VERBOSE PROFILE

STAGES=(
    "00:Core Server APT Packages:${SCRIPT_DIR}/scripts/00-base-packages.sh"
    "01:Security Hardening (UFW, fail2ban, SSH):${SCRIPT_DIR}/scripts/01-security-hardening.sh"
    "02:Headless Shell Dotfiles:${SCRIPT_DIR}/scripts/02-shell-dotfiles.sh"
    "03:Docker CE & Compose Runtime:${SCRIPT_DIR}/scripts/03-docker-runtime.sh"
)

if [[ "${PROFILE}" == "docker" || "${TARGET_STAGE}" == "03" ]]; then
    MAX_STAGE="03"
else
    MAX_STAGE="02"
fi

SUDO_PID=""
cleanup() {
    local exit_code=$?
    if [[ -n "${SUDO_PID}" ]]; then
        kill "${SUDO_PID}" 2>/dev/null || true
    fi
    exit "${exit_code}"
}
trap cleanup EXIT INT TERM

# Check target OS advisory when running live
if ! is_ubuntu_server; then
    if [[ "${DRY_RUN}" == "true" ]]; then
        log_warn "Host does not identify as Ubuntu Server; continuing because --dry-run is active."
    else
        log_warn "Host does not identify as Ubuntu Server (${SERVER_OS_RELEASE:-/etc/os-release}). Proceed with caution."
    fi
fi

# Authenticate sudo up front only for live privileged stages (00, 01, 03) when not root
needs_sudo=false
if [[ -z "${TARGET_STAGE}" ]] || [[ "${TARGET_STAGE}" =~ ^(00|01|03)$ ]]; then
    if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
        needs_sudo=true
    fi
fi

if [[ "${DRY_RUN}" == "false" && "${needs_sudo}" == "true" ]]; then
    log_info "Administrative privileges required. Authenticating with sudo..."
    sudo -v || { log_error "Sudo authentication failed. Aborting."; exit 1; }
    (while true; do sudo -n -v; sleep 50; done 2>/dev/null) &
    SUDO_PID=$!
fi

echo -e "${BOLD}${BLUE}=====================================================${NC}"
echo -e "${BOLD}${BLUE}   server-setup Headless Ubuntu Server Provisioner   ${NC}"
echo -e "${BOLD}${BLUE}=====================================================${NC}"
echo -e "  ${CYAN}PROFILE:${NC} ${PROFILE}"
if [[ "${DRY_RUN}" == "true" ]]; then
    echo -e "  ${YELLOW}MODE:${NC}    Dry-Run (simulating execution)"
else
    echo -e "  ${GREEN}MODE:${NC}    Live Provisioning"
fi
echo -e "${BOLD}${BLUE}=====================================================${NC}"

for item in "${STAGES[@]}"; do
    IFS=':' read -r stage_id stage_name script_path <<< "${item}"

    if [[ -n "${TARGET_STAGE}" && "${TARGET_STAGE}" != "${stage_id}" ]]; then
        continue
    fi

    if [[ "${stage_id}" == "03" && "${PROFILE}" != "docker" && "${TARGET_STAGE}" != "03" ]]; then
        log_info "Skipping stage 03 (${stage_name}) — requires --profile docker or --stage 03."
        continue
    fi

    echo -e "\n${BOLD}${BLUE}[${stage_id}/${MAX_STAGE}] ${stage_name}${NC}"
    extra_args=("--profile" "${PROFILE}")
    [[ "${DRY_RUN}" == "true" ]] && extra_args+=("--dry-run")
    [[ "${VERBOSE}" == "true" ]] && extra_args+=("--verbose")

    bash "${script_path}" "${extra_args[@]}"
done

echo -e "\n${BOLD}${GREEN}=====================================================${NC}"
echo -e "${BOLD}${GREEN}   ✔ server-setup Provisioning Finished Successfully!${NC}"
echo -e "${BOLD}${GREEN}=====================================================${NC}"
