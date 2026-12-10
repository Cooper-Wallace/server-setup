#!/usr/bin/env bash
# ==============================================================================
# Stage 00: Install Core Headless Server APT Packages
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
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

APT_LIST="${REPO_ROOT}/manifests/apt-server.list"
if [[ ! -f "${APT_LIST}" ]]; then
    log_error "Package manifest not found: ${APT_LIST}"
    exit 1
fi

mapfile -t PACKAGES < <(grep -vE '^\s*(#|$)' "${APT_LIST}" || true)
if [[ ${#PACKAGES[@]} -eq 0 ]]; then
    log_warn "No packages listed in ${APT_LIST}; nothing to install."
    exit 0
fi

log_info "Stage 00: Refreshing APT metadata and installing ${#PACKAGES[@]} server packages..."
run_privileged env DEBIAN_FRONTEND=noninteractive apt-get update -qq
run_privileged env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "${PACKAGES[@]}"

log_success "Stage 00 complete: core server packages provisioned."
