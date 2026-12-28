#!/usr/bin/env bash
# ==============================================================================
# Stage 02: Deploy Minimal Headless Shell Dotfiles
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

DOTFILES_DIR="${REPO_ROOT}/dotfiles"

link_dotfile() {
    local src="$1"
    local dest="$2"
    if [[ ! -f "${src}" ]]; then
        log_error "Missing dotfile source: ${src}"
        return 1
    fi
    run_safe ln -sf "${src}" "${dest}"
}

log_info "Stage 02: Deploying minimal headless shell ergonomics to ${HOME}..."

link_dotfile "${DOTFILES_DIR}/readline/.inputrc" "${HOME}/.inputrc"
link_dotfile "${DOTFILES_DIR}/tmux/.tmux.conf" "${HOME}/.tmux.conf"
link_dotfile "${DOTFILES_DIR}/bash/.bash_aliases" "${HOME}/.bash_aliases"

# Ensure ~/.bashrc sources ~/.bash_aliases idempotently
BASHRC="${HOME}/.bashrc"
SOURCE_BLOCK='[ -f ~/.bash_aliases ] && . ~/.bash_aliases'
if [[ -f "${BASHRC}" ]] && grep -Fq ".bash_aliases" "${BASHRC}"; then
    log_info "${HOME}/.bashrc already references .bash_aliases."
else
    if [[ "${DRY_RUN}" == "true" ]]; then
        log_dry "Ensure ${BASHRC} sources ${HOME}/.bash_aliases"
    else
        printf '\n# Added by server-setup Stage 02\n%s\n' "${SOURCE_BLOCK}" >> "${BASHRC}"
    fi
fi

log_success "Stage 02 complete: headless shell dotfiles deployed."
