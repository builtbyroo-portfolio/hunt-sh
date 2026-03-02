#!/usr/bin/env bash
# ╔══════════════════════════════════════════════════════════════╗
# ║  lib.sh — Shared functions for hunt.sh and scripts/          ║
# ║  Source this file, do not execute directly.                   ║
# ╚══════════════════════════════════════════════════════════════╝

# Guard against direct execution
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "lib.sh is a library — source it, don't execute it."
    echo "  source lib.sh"
    exit 1
fi

# ── Path Defaults ───────────────────────────────────────────────
HUNT_DIR="${HUNT_DIR:-$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")}"
BHEH_DIR="${BHEH_DIR:-${HUNT_DIR}/bheh_tools}"
SCRIPTS_DIR="${SCRIPTS_DIR:-${HUNT_DIR}/scripts}"
NUCLEI_TEMPLATES="${NUCLEI_TEMPLATES:-${HOME}/nuclei-templates}"
SECLISTS="${SECLISTS:-/usr/share/seclists}"
THREADS="${THREADS:-30}"
SUBMITTED_FILE="${SUBMITTED_FILE:-${HUNT_DIR}/submitted_findings.txt}"

# ── Custom User-Agent (for program compliance) ────────────────
# Set HUNT_UA env var to override User-Agent on all tools.
# Example: HUNT_UA="bugcrowd" ./hunt.sh ...
HUNT_UA="${HUNT_UA:-}"
HUNT_UA_ARGS=()
HUNT_UA_CURL=()
HUNT_UA_DALFOX=()
HUNT_UA_NIKTO=()
if [ -n "$HUNT_UA" ]; then
    HUNT_UA_ARGS=(-H "User-Agent: ${HUNT_UA}")       # httpx, nuclei, katana, ffuf, crlfuzz
    HUNT_UA_CURL=(--user-agent "${HUNT_UA}")           # curl
    HUNT_UA_DALFOX=(--user-agent "${HUNT_UA}")         # dalfox
    HUNT_UA_NIKTO=(-useragent "${HUNT_UA}")            # nikto
fi

# ── Colors ──────────────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
CYAN='\033[0;36m'; BOLD='\033[1m'; NC='\033[0m'

# ── Logging ─────────────────────────────────────────────────────
log()  { echo -e "${GREEN}[+]${NC} $*"; }
warn() { echo -e "${YELLOW}[!]${NC} $*"; }
err()  { echo -e "${RED}[✗]${NC} $*"; }
info() { echo -e "${CYAN}[*]${NC} $*"; }
phase_header() { echo -e "\n${BOLD}═══ PHASE $1: $2 ═══${NC}"; }

# ── Utility ─────────────────────────────────────────────────────
count_lines() { wc -l < "$1" 2>/dev/null | tr -d ' ' || echo 0; }

check_tool() {
    if ! command -v "$1" &>/dev/null; then
        warn "Missing: $1 (install with: sudo pacman -S $1)"
        return 1
    fi
    return 0
}

# Check for a BHEH tool by relative path under BHEH_DIR
# Usage: check_bheh "TerminatorZ/TerminatorZ.sh" && ...
check_bheh() {
    local relpath="$1"
    if [ -e "${BHEH_DIR}/${relpath}" ]; then
        return 0
    fi
    return 1
}

# Exit with error if required input file is missing or empty
# Usage: require_file "$urls_file" "URLs file"
require_file() {
    local filepath="$1" label="${2:-file}"
    if [ ! -f "$filepath" ]; then
        err "Required ${label} not found: ${filepath}"
        exit 1
    fi
    if [ ! -s "$filepath" ]; then
        warn "${label} is empty: ${filepath}"
    fi
}

# ── Common Argument Parser ──────────────────────────────────────
# Sets: DOMAIN, DOMAINS_FILE, URLS_FILE, OUT_DIR, THREADS, SCRIPT_NAME
# Usage: parse_common_args "$@"  (after setting SCRIPT_NAME and SCRIPT_DESC)
parse_common_args() {
    DOMAIN="${DOMAIN:-}"
    DOMAINS_FILE="${DOMAINS_FILE:-}"
    URLS_FILE="${URLS_FILE:-}"
    OUT_DIR="${OUT_DIR:-./out}"

    while [[ $# -gt 0 ]]; do
        case "$1" in
            -d|--domain)   DOMAIN="$2"; shift 2 ;;
            --domains)     DOMAINS_FILE="$2"; shift 2 ;;
            -u|--urls)     URLS_FILE="$2"; shift 2 ;;
            -o|--out)      OUT_DIR="$2"; shift 2 ;;
            -t|--threads)  THREADS="$2"; shift 2 ;;
            --submitted)   SUBMITTED_FILE="$2"; shift 2 ;;
            --hailmary)    HAILMARY=1; shift ;;
            --platform)    PLATFORM="$2"; shift 2 ;;
            --keyword)     KEYWORD="$2"; shift 2 ;;
            -h|--help)     script_usage; exit 0 ;;
            *)             err "Unknown option: $1"; script_usage; exit 1 ;;
        esac
    done

    mkdir -p "$OUT_DIR"
}

# Default usage — override per-script by defining script_usage() before sourcing
if ! declare -f script_usage &>/dev/null; then
    script_usage() {
        echo "Usage: ${SCRIPT_NAME:-$(basename "$0")} [OPTIONS]"
        echo ""
        echo "Options:"
        echo "  -d, --domain DOMAIN    Target domain"
        echo "  --domains FILE         File with domains (one per line)"
        echo "  -u, --urls FILE        File with URLs (one per line)"
        echo "  -o, --out DIR          Output directory (default: ./out)"
        echo "  -t, --threads N        Concurrency level (default: ${THREADS})"
        echo "  --submitted FILE       Submitted findings tracker"
        echo "  -h, --help             Show this help"
    }
fi

# ── Dedup / Submitted Findings Tracker ──────────────────────────
init_submitted() {
    if [ ! -f "$SUBMITTED_FILE" ]; then
        cat > "$SUBMITTED_FILE" << 'SUBEOF'
# submitted_findings.txt — Tracks already-reported findings to prevent duplicates
# Add one host/URL/pattern per line. Scripts will exclude matches from reports.
# Lines starting with # are comments. Matching is case-insensitive substring.
#
# Examples:
#   flashpaper.chime.com          # Excludes any finding on this host
#   research.pinterest.com/admin  # Excludes this specific path
#   CVE-2024-1234                 # Excludes a specific CVE by ID
SUBEOF
        log "Created submitted findings tracker: ${SUBMITTED_FILE}"
    fi
}

is_duplicate() {
    local line="$1"
    [ ! -f "$SUBMITTED_FILE" ] && return 1
    while IFS= read -r pattern; do
        [[ "$pattern" =~ ^[[:space:]]*# ]] && continue
        [[ -z "${pattern// }" ]] && continue
        if echo "$line" | grep -qiF "$pattern"; then
            return 0
        fi
    done < "$SUBMITTED_FILE"
    return 1
}

filter_submitted() {
    local input_file="$1"
    local output_file="$2"
    [ ! -f "$input_file" ] && return
    [ ! -f "$SUBMITTED_FILE" ] && cp "$input_file" "$output_file" && return

    local total
    total=$(count_lines "$input_file")
    > "$output_file"
    local dupes=0
    while IFS= read -r line; do
        if is_duplicate "$line"; then
            ((dupes++)) || true
        else
            echo "$line" >> "$output_file"
        fi
    done < "$input_file"
    local kept
    kept=$(count_lines "$output_file")
    if [ "$dupes" -gt 0 ]; then
        warn "Dedup: removed ${dupes} previously-submitted findings (${kept}/${total} kept)"
    fi
}

mark_submitted() {
    local pattern="$1"
    local note="${2:-}"
    echo "${pattern}  # ${note} — submitted $(date +%Y-%m-%d)" >> "$SUBMITTED_FILE"
    log "Marked as submitted: ${pattern}"
}

list_submitted() {
    if [ ! -f "$SUBMITTED_FILE" ]; then
        warn "No submitted findings file found"
        return
    fi
    echo -e "${BOLD}── Previously Submitted Findings ──${NC}"
    grep -v '^[[:space:]]*#' "$SUBMITTED_FILE" | grep -v '^[[:space:]]*$' | while IFS= read -r line; do
        echo "  - ${line}"
    done
    local count
    count=$(grep -cv '^[[:space:]]*#\|^[[:space:]]*$' "$SUBMITTED_FILE" 2>/dev/null || echo 0)
    echo "  Total: ${count} patterns"
}
