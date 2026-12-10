# server-setup

**Layer 0** headless-only, security-first provisioning repository for **Ubuntu Server LTS**.

`server-setup` is the server sibling to `riced-linux` (user desktops & workstations) following the two-repository split architecture ([ADR-001](docs/decisions/ADR-001-server-setup-architecture.md)). It contains **zero GUI, Wayland, KDE Plasma, Flatpak, or desktop assets**—focusing strictly on minimal server packages, SSH/firewall hardening, headless shell ergonomics, and optional container runtime provisioning.

## Key Principles

- **Headless Only**: Targets Ubuntu Server LTS instances (bare-metal homelab hosts, VMs, and VPS nodes).
- **Security-First Defaults**: Configures UFW (allowing OpenSSH before enabling), `unattended-upgrades`, `fail2ban`, and a validated `/etc/ssh/sshd_config.d/99-server-setup.conf` drop-in (`sshd -t` checked before reload).
- **Idempotent & Dry-Run Safe**: Every stage supports `--dry-run` (`-n`) and is safe to re-run across existing servers.
- **Modular Profiles**: Choose between `base` (packages, hardening, shell dotfiles) and `docker` (adds Docker CE + Compose v2 plugin).

## Quickstart

```bash
# 1. Clone the repository
git clone https://github.com/Cooper-Wallace/server-setup.git
cd server-setup

# 2. Preview actions safely without modifying the host
./bootstrap.sh --dry-run

# 3. Provision a base headless Ubuntu server (stages 00-02)
./bootstrap.sh --profile base

# 4. Provision with Docker CE + Compose v2 (stages 00-03)
./bootstrap.sh --profile docker

# 5. Run a single stage (e.g., security hardening or Docker only)
./bootstrap.sh --stage 01 --dry-run
./bootstrap.sh --stage 03
```

### CLI Options

| Flag | Description |
| --- | --- |
| `-p, --profile <base\|docker>` | Provisioning profile (`base` default; `docker` includes stage `03`) |
| `-n, --dry-run` | Simulate commands without modifying the host |
| `-v, --verbose` | Stream full command output live |
| `-s, --stage <00-03>` | Execute only a single stage (`00`, `01`, `02`, or `03`) |
| `-h, --help` | Display usage and stage descriptions |

## Repository Layout

```text
.
├── AGENTS.md                   # Agent directives for headless server automation
├── GEMINI.md -> AGENTS.md      # Symlink for tool compatibility
├── README.md                   # Quickstart and repository overview
├── bootstrap.sh                # Master orchestrator (--profile base|docker)
├── bin/                        # Standalone server helper binaries
├── docs/
│   └── decisions/
│       └── ADR-001-server-setup-architecture.md
├── dotfiles/
│   ├── bash/.bash_aliases      # Server ops aliases (ports, logs, update-all)
│   ├── readline/.inputrc       # Case-insensitive completion & history search
│   └── tmux/.tmux.conf         # Ctrl-a prefix, vim nav, hostname status bar
├── manifests/
│   └── apt-server.list         # Core headless APT package manifest
├── scripts/
│   ├── lib/common.sh           # Logging, command guards, OS detection
│   ├── 00-base-packages.sh     # Stage 00: Core APT packages
│   ├── 01-security-hardening.sh # Stage 01: UFW, unattended-upgrades, fail2ban, sshd
│   ├── 02-shell-dotfiles.sh    # Stage 02: Minimal headless shell ergonomics
│   └── 03-docker-runtime.sh    # Stage 03: Docker CE + Compose plugin (--profile docker)
└── tests/
    └── test_bootstrap.py       # Bash syntax, dry-run, OS check & guarded failure tests
```

## Testing

Run the automated test suite after making any changes:

```bash
python3 -m unittest discover tests -v
```
