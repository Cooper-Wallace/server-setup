# ADR-001: `server-setup` Architecture & Two-Repository Split

- **Status**: Accepted
- **Date**: 2026-12-10

---

## Context

Infrastructure provisioning across personal workstations and servers spans two fundamentally different operational targets:

1. **Interactive User Desktops (`riced-linux`)**: Workstations and gaming desktops running KDE Plasma 6 on Wayland (Kubuntu LTS and immutable Bazzite Desktop), requiring GUI themes, fonts, desktop Flatpaks/Snaps, and user-space desktop services.
2. **Headless Servers (`server-setup`)**: Ubuntu Server LTS hosts (homelab nodes, VMs, and cloud VPS instances) accessed exclusively over SSH, requiring minimal CLI utilities, strict firewall/SSH hardening, automated security patching, and optional container runtimes.

Combining both targets into a single repository creates desktop/server cross-contamination, bloated package manifests, and unnecessary risk when applying server hardening rules.

---

## Decision

### 1. Two-Repository Split (`riced-linux` vs. `server-setup`)
- **`riced-linux`** owns interactive user desktops (desktop dotfiles, fonts, KDE Plasma 6 configuration, desktop profiles).
- **`server-setup`** owns **Layer 0** headless **Ubuntu Server LTS** provisioning with **zero GUI, Wayland, Plasma, or desktop assets**.

### 2. Security-First Baseline (`01-security-hardening.sh`)
- **UFW Firewall**: Default-deny incoming, default-allow outgoing, with `OpenSSH` explicitly allowed *before* enabling UFW to prevent remote SSH lockout.
- **Automated Security Patching**: Enable `unattended-upgrades` for timely unattended security updates.
- **Brute-Force Mitigation**: Enable `fail2ban` with an active `sshd` jail.
- **SSH Drop-In Hardening**: Manage `/etc/ssh/sshd_config.d/99-server-setup.conf` rather than overwriting `/etc/ssh/sshd_config`, always validating syntax via `sshd -t` before reloading the SSH daemon and preserving public-key authentication.

### 3. Modular Profiles (`base` vs. `docker`)
- **`base` (default)**: Runs stages `00` (core APT packages), `01` (security hardening), and `02` (headless shell dotfiles: `.inputrc`, `.tmux.conf`, `.bash_aliases`), skipping stage `03`.
- **`docker`**: Runs stages `00`–`03`, adding idempotent installation of Docker CE and the Docker Compose v2 plugin via the official Docker APT repository.
- Individual stages can also be targeted directly via `--stage <00-03>`.

### 4. Future Evolution Path (cloud-init / Ansible)
- `server-setup` serves as the deterministic single-node **Layer 0** bootstrapper.
- If the server fleet grows beyond manual SSH bootstrapping, `cloud-init` user-data templates can invoke `./bootstrap.sh --profile <base|docker>` on first boot, or **Ansible** playbooks can wrap these idempotent stages for multi-host orchestration without rewriting core hardening logic.

---

## Consequences

- **Zero Desktop Bloat**: Servers stay lean with minimal attack surface and fast provisioning times.
- **Safe Re-entrancy**: `--dry-run` simulation and idempotent checks let operators inspect changes safely before mutating live hosts.
- **Clear Governance**: Aligned with `repokit` Bash repository standards (`bin/`, `scripts/`, `tests/`, `docs/decisions/`, and CI validation).
