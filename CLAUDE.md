# CLAUDE.md — hunt.sh

## What This Tool Does

hunt.sh is a **17-phase automated bug bounty hunting orchestrator** written in Bash. It runs a full pipeline — from subdomain recon through vulnerability exploitation and report generation — against one or more target domains. Each phase delegates to a standalone script in `scripts/`, making the pipeline both resumable and independently testable.

**Pipeline overview:**

| Phase | Script | What it does |
|-------|--------|--------------|
| 1 | `recon.sh` | subfinder, httpx (live host probe + header analysis), dnsx (CNAME chain → dangling CNAMEs), gau + katana (URL crawl), arjun (parameter discovery), nmap, ZoomeyeSearch |
| 2 | `waf_bypass.sh` | WAF detection (EvilWAF), Cloudflare geo-bypass (CF-GeoBypasser) |
| 3 | `quick_sweep.sh` | TerminatorZ — fast 24+ vulnerability type sweep |
| 4 | `nuclei_scan.sh` | nuclei with crit/high/med/exposure + takeover + CORS + DNS + panel templates; Nucleimonst3r hail-mary mode |
| 5 | `secrets.sh` | SecretFinder, LinkFinder, cariddi, gitleaks, nuclei, regex grep — JS secret extraction with noise filtering (skips Amplitude, Sentry, Segment) |
| 6 | `vuln_xss.sh` | dalfox + FormPoison; CSP validation on findings |
| 7 | `vuln_sqli.sh` | SQLMutant, ghauri, sqlmap |
| 8 | `vuln_ssrf.sh` | Parameter extraction, internal IP probing (169.254.169.254), interactsh OOB callbacks |
| 9 | `vuln_redirect.sh` | Open redirect probing via parameterized URL extraction |
| 10 | `admin_hunt.sh` | ffuf + 60+ known misconfig endpoints (Vault, Metabase, Airflow, Spring Actuator, etc.) |
| 11 | `misc_scans.sh` | CORS scanning, header info disclosure, crlfuzz, nikto, directory fuzzing, 403 bypass |
| 12 | `takeover_exploiter.sh` | CNAME verification, service fingerprinting, nuclei takeover templates (74 fingerprints) |
| 13 | `jwt_attack.sh` | JWT extraction from JS/URLs/responses, alg:none, HMAC brute-force, key confusion, claim manipulation |
| 14 | `idor_hunter.sh` | Auth removal, ID manipulation, horizontal access (token swap), method switching; Python helper `idor_hunter.py` |
| 15 | `proto_polluter.sh` | JSON body + query param prototype pollution (`__proto__`, `constructor`); Python helper `proto_polluter.py` |
| 16 | `race_condition.sh` | Concurrent aiohttp request bursts, duplicate success detection, timing analysis; Python helper `race_condition.py` |
| 16.5 | _(inline)_ | Auto-validation — re-probes each finding for live status; type-aware CSP/CORS/IDOR checks; populates `priority_findings.txt` |
| 17 | _(inline)_ | Report generation — Markdown report + JSON manifest; deduplicates against `submitted_findings.txt` |

---

## Architecture

```
hunt.sh                  — Orchestrator: parses args, runs phases, generates report
lib.sh                   — Shared library: logging, color, arg parsing, dedup tracker
scripts/                 — One script per phase (each runs standalone or via hunt.sh)
  recon.sh               — Phase 1
  waf_bypass.sh          — Phase 2
  quick_sweep.sh         — Phase 3
  nuclei_scan.sh         — Phase 4
  secrets.sh             — Phase 5
  vuln_xss.sh            — Phase 6
  vuln_sqli.sh           — Phase 7
  vuln_ssrf.sh           — Phase 8
  vuln_redirect.sh       — Phase 9
  admin_hunt.sh          — Phase 10
  misc_scans.sh          — Phase 11
  takeover_exploiter.sh  — Phase 12
  jwt_attack.sh          — Phase 13
  idor_hunter.sh         — Phase 14  (+ idor_hunter.py)
  proto_polluter.sh      — Phase 15  (+ proto_polluter.py)
  race_condition.sh      — Phase 16  (+ race_condition.py)
  scope.sh               — ScopeHunter integration (optional pre-run)
bheh_tools/              — Optional BHEH toolkit integrations (evilwaf, TerminatorZ, etc.)
submitted_findings.txt   — Cross-hunt dedup tracker (one pattern/URL per line)
install.sh               — Cross-platform dependency installer
```

### lib.sh — Shared Library

Every script in `scripts/` sources `lib.sh` for:

- `log / warn / err / info / phase_header` — colored logging
- `check_tool / check_bheh` — dependency validation
- `parse_common_args` — unified `-d`, `-u`, `-o`, `-t`, `--submitted` argument handling
- `require_file` — fail-fast on missing inputs
- `init_submitted / is_duplicate / filter_submitted / mark_submitted` — dedup tracker
- `HUNT_UA` / `HUNT_UA_ARGS` — per-tool user-agent injection arrays

### BHEH Tools (Optional)

`bheh_tools/` is expected to contain optional BHEH security tools:
- `evilwaf/evilwaf.py` — WAF detection (Phase 2)
- `TerminatorZ/TerminatorZ.sh` — quick sweep (Phase 3)
- `Nucleimonst3r/Nucleimonst3r.sh` — nuclei hail-mary (Phase 4)
- `FormPoison/formpoison.py` — XSS form poisoning (Phase 6)
- `SQLMutant/SQLMutant.sh` — SQLi (Phase 7)
- `flareprox/flareprox.py` — HTTP proxy for traffic masking
- `ScopeHunter/ScopeHunter.sh` — scope discovery
- `ZoomeyeSearch` — ZoomEye OSINT
- `CF-GeoBypasser-Cyberpunk-Framework/` — Cloudflare bypass

Missing BHEH tools are warned on startup but do not abort the hunt.

---

## Install

```bash
bash install.sh
```

Detects apt / pacman / dnf / Homebrew and installs required + optional tools for the detected platform. Then installs hunt.sh to `/usr/local/bin/hunt`.

**Required tools:** `subfinder`, `httpx`, `gau`, `katana`, `nuclei`, `ffuf`, `dalfox`, `nmap`, `curl`

**Optional tools:** `arjun`, `crlfuzz`, `commix`, `nikto`, `ghauri`, `cariddi`, `linkfinder`, `secretfinder`, `gitleaks`, `trufflehog`, `interactsh-client`, `dnsx`, `dig`, `whatweb`

---

## Usage

### Interactive mode (guided prompts)
```bash
./hunt.sh
```

### CLI mode
```bash
./hunt.sh --target "Acme Corp" --domains domains.txt --platform bugcrowd
./hunt.sh -t "Acme Corp" -d domains.txt -p hackerone --bounty "\$25000" --threads 40
```

### Resume an interrupted hunt
```bash
./hunt.sh --resume ./hunts/Acme_Corp_20260424_120000
```

Resume reads `hunt_config.json` from the output directory, then skips any phase already recorded in `phase_status.txt`.

### Run a single phase standalone
```bash
./scripts/recon.sh --domains domains.txt -o ./out -t 30
./scripts/vuln_xss.sh --urls parameterized_urls.txt -o ./out
./scripts/nuclei_scan.sh --urls urls.txt -o ./out
```

### Dedup tracker
```bash
# Mark a finding as already submitted (excluded from future reports)
./hunt.sh --mark-submitted "flashpaper.chime.com" "H1-12345"

# List all submitted patterns
./hunt.sh --list-submitted
```

---

## Output

All output lands in `hunts/{Target}_{timestamp}/`:

| File | Contents |
|------|----------|
| `hunt_config.json` | Target, platform, domains, threads, timestamp |
| `phase_status.txt` | Completed phases + duration (enables resume) |
| `urls.txt` | Live URLs (httpx-probed) |
| `all_urls.txt` | All discovered URLs (gau + katana combined) |
| `js_files.txt` | JavaScript files found |
| `parameterized_urls.txt` | URLs with query parameters (fed to XSS/SQLi/SSRF/redirect) |
| `dangling_cnames.txt` | CNAME records with no A record (takeover candidates) |
| `{type}_findings.txt` | One file per finding category (nuclei, xss, sqli, ssrf, etc.) |
| `validated_findings.txt` | All findings with live-probe status (`[CONFIRMED:200]` / `[UNCONFIRMED:000]`) |
| `priority_findings.txt` | High-confidence findings — triage these first |
| `cors_findings.txt` | CORS origin-reflection findings |
| `header_info_disclosure.txt` | Response headers leaking tech stack info |
| `manifest.json` | Machine-readable summary: counts, durations, paths |
| `{Target}_REPORT.md` | Full Markdown hunt report |

---

## Environment Variables

| Variable | Default | Purpose |
|----------|---------|---------|
| `BHEH_DIR` | `{hunt_dir}/bheh_tools` | Path to BHEH optional tools |
| `SCRIPTS_DIR` | `{hunt_dir}/scripts` | Path to phase scripts |
| `NUCLEI_TEMPLATES` | `~/nuclei-templates` | nuclei templates directory |
| `SECLISTS` | `/usr/share/seclists` | SecLists wordlists base path |
| `THREADS` | `30` | Default concurrency |
| `SUBMITTED_FILE` | `{hunt_dir}/submitted_findings.txt` | Dedup tracker path |
| `HUNT_UA` | _(empty)_ | Custom User-Agent for all tools |
| `FLAREPROX_URL` | _(empty)_ | HTTP proxy URL (Flareprox) |

---

## Key Design Decisions

- **Error recovery**: Phase failures warn and continue — a broken tool does not abort the hunt.
- **Resume support**: `phase_status.txt` records completed phases by name. `--resume` skips them.
- **Dedup across hunts**: `submitted_findings.txt` persists patterns across runs; Phase 17 strips matches before writing the report.
- **Type-aware validation**: Phase 16.5 validates findings differently per type — CORS checks origin reflection, XSS checks for CSP nonces, admin checks body size, nuclei elevates crit/high severity.
- **BHEH optional**: All BHEH tool invocations check existence before running. Missing tools are warned, not fatal.
- **User-Agent compliance**: `HUNT_UA` propagates through tool-specific argument arrays to httpx, nuclei, katana, ffuf, dalfox, nikto, and curl.

---

## Extending

To add a new phase:

1. Create `scripts/newphase.sh` — source `lib.sh`, call `parse_common_args "$@"`, write findings to `${OUT_DIR}/newphase_findings.txt`.
2. Add a `run_phase N "newphase" "newphase.sh" ...` call in `hunt.sh`'s `main()`.
3. Add `newphase` to the `validate_findings` array and the report generation section.
4. Add `newphase` to the `check_deps` scripts array.

---

*Tool: hunt.sh v4.0 | Author: Sharon-Needles | Platform: BlackArch / Kali / macOS*
