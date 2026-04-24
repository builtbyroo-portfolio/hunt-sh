# ENHANCEMENTS.md — hunt.sh

## Origin

hunt.sh is an **original Sharon-Needles tool** — not a fork of any upstream project. This file tracks additions and improvements made beyond the initial release.

---

## Added: `install.sh` — Cross-Platform Dependency Installer

**File:** `install.sh`  
**Date:** 2026-04-24

### What it does

Detects the host package manager and installs all required and optional hunt.sh dependencies in one command:

```bash
bash install.sh
```

### Platform support

| Platform | Detection | Package manager used |
|----------|-----------|----------------------|
| Debian / Ubuntu / Kali / Parrot | `apt-get` present | `apt-get` + `go install` |
| Arch / BlackArch | `pacman` present | `pacman -S` (BlackArch repos) + `go install` |
| Fedora / RHEL | `dnf` present | `dnf` + `go install` |
| macOS | `brew` present | `brew` + ProjectDiscovery tap + `go install` |

### Dependencies installed

**Required (hunt aborts if missing):**
- `curl`, `nmap`, `jq`, `git`, `python3`
- `subfinder`, `httpx`, `gau`, `katana`, `nuclei`, `ffuf`, `dalfox`

**Optional (phases degrade gracefully if absent):**
- `dnsx`, `waybackurls`, `trufflehog`, `sqlmap`, `amass`
- `arjun`, `crlfuzz`, `nikto`, `ghauri`, `cariddi`, `gitleaks`, `interactsh-client`

### After install

hunt.sh is symlinked to `/usr/local/bin/hunt` so it can be invoked as `hunt` from anywhere.

The installer also reminds users to add `~/go/bin` to `$PATH` if it is not already present, since most optional tools install there via `go install`.

---

## Planned Enhancements

- `--dry-run` flag: print which phases would run without executing them
- `--phase N` flag: run a single specific phase by number (without needing to call the script directly)
- `--output-format json`: emit structured JSON findings alongside or instead of plain text
- nuclei template auto-update on each run (`nuclei -update-templates`)
- Slack/Discord webhook support for real-time finding alerts
- Docker image for zero-dependency portable execution
