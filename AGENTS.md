# server-setup - Agent Directives & Architecture

Welcome to **`server-setup`**, Cooper Wallace's **Layer 0** headless-only, security-first **Ubuntu Server LTS** provisioning repository.

> **Two-Repository Scope Boundary**: `server-setup` targets **headless Ubuntu Server LTS** hosts only. Interactive desktop environments, KDE Plasma 6, Wayland, Flatpak, Nerd Fonts, and GUI tooling belong exclusively in `riced-linux` and must never be added here.

---

## 1. Repository Layout

```text
.
├── AGENTS.md                    # Primary agent instructions (GEMINI.md symlinks here)
├── README.md                    # Human-oriented quickstart and CLI reference
├── bootstrap.sh                 # Master orchestrator (--profile base|docker)
├── bin/                         # Server utility scripts/binaries
├── docs/decisions/              # Architecture Decision Records (ADRs)
├── dotfiles/                    # Minimal headless shell configs (.inputrc, .tmux.conf, .bash_aliases)
├── manifests/                   # Declarative APT package lists (apt-server.list)
├── scripts/
│   ├── lib/common.sh            # Shared logging, run_safe(), check_cmd(), is_ubuntu_server()
│   ├── 00-base-packages.sh      # Stage 00: Core server APT packages
│   ├── 01-security-hardening.sh # Stage 01: UFW, unattended-upgrades, fail2ban, sshd drop-in
│   ├── 02-shell-dotfiles.sh     # Stage 02: Deploy headless shell ergonomics
│   └── 03-docker-runtime.sh     # Stage 03: Idempotent Docker CE + Compose v2 installation
└── tests/
    └── test_bootstrap.py        # Syntax, dry-run, OS detection, and guarded failure tests
```

---

## 2. Guiding Principles for Agent Interactions

1. **Strict Headless Scope (Ubuntu Server LTS)**:
   - Never introduce desktop environments, GUI packages, Flatpak/Snap desktop apps, audio servers, or display-server tooling.
   - Keep dependencies minimal and server-appropriate (`manifests/apt-server.list`).

2. **SSH & Firewall Lockout Prevention (Critical)**:
   - **UFW ordering**: Always add explicit SSH allow rules (`ufw allow OpenSSH`) **before** enabling UFW (`ufw --force enable`).
   - **SSH config validation**: Always validate `/etc/ssh/sshd_config.d/99-server-setup.conf` with `sshd -t` before reloading `ssh`/`sshd`. If validation fails, roll back the drop-in immediately.
   - **Preserve key-based access**: Keep `PubkeyAuthentication yes` enabled and never disable password authentication unless SSH authorized keys are verified present (or explicitly configured safely).

3. **Idempotence & `--dry-run` Parity**:
   - Every provisioning script in `scripts/` and `bootstrap.sh` must be safe to re-run without duplicating config entries or breaking active services.
   - Every mutating command or privileged system change must honor `--dry-run` (`DRY_RUN=true`) via `run_safe` or explicit dry-run guards.
   - Never hardcode `/home/cooper`; always resolve `$HOME` dynamically.

4. **Bash Safety Standards**:
   - Start every executable Bash script with `#!/usr/bin/env bash` and `set -euo pipefail`.
   - Write ShellCheck-clean Bash (quote variable expansions, avoid unguarded subshells, source `scripts/lib/common.sh` cleanly).

5. **Verification**:
   - Run `python3 -m unittest discover tests -v` after modifying `bootstrap.sh`, `scripts/`, or `tests/`.
   - Ensure `bash -n` passes on all shell scripts and both happy-path dry-runs and guarded failure tests pass.
