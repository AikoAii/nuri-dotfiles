# shellcheck shell=bash
# Nuri shared helper library (source-only; do NOT execute directly).
# Keep this file free of shell option mutations (set/shopt) and side effects.

# Guard against duplicate sourcing within the same shell.
if [[ -n "${_NURI_COMMON_LOADED:-}" ]]; then
    return 0
fi
_NURI_COMMON_LOADED=1

nuri_has() {
    command -v "$1" >/dev/null 2>&1
}

nuri_log() {
    printf '[nuri] %s\n' "$*" >&2
}

nuri_warn() {
    printf '[nuri] WARN: %s\n' "$*" >&2
}

nuri_err() {
    printf '[nuri] ERROR: %s\n' "$*" >&2
}

nuri_notify() {
    local title="${1:-Nuri}"
    local message="${2:-}"
    local urgency="${3:-normal}"

    case "$urgency" in
        low|normal|critical) ;;
        *) urgency="normal" ;;
    esac

    if nuri_has notify-send && [[ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]]; then
        if notify-send -a "Nuri" -u "$urgency" -- "$title" "$message" >/dev/null 2>&1; then
            return 0
        fi
    fi

    if [[ -n "$message" ]]; then
        printf '[nuri] %s: %s\n' "$title" "$message" >&2
    else
        printf '[nuri] %s\n' "$title" >&2
    fi
}

nuri_json_escape() {
    local s="${1:-}"
    s="${s//\\/\\\\}"
    s="${s//\"/\\\"}"
    s="${s//$'\n'/\\n}"
    s="${s//$'\r'/\\r}"
    s="${s//$'\t'/\\t}"
    s="${s//$'\b'/\\b}"
    s="${s//$'\f'/\\f}"
    s="${s//[[:cntrl:]]/}"
    printf '%s' "$s"
}

nuri_repo_root() {
    if [[ -n "${NURI_REPO_ROOT:-}" && -d "${NURI_REPO_ROOT}" ]]; then
        printf '%s\n' "$NURI_REPO_ROOT"
        return 0
    fi

    local src="${BASH_SOURCE[0]}"
    local dir
    if nuri_has readlink; then
        src="$(readlink -f -- "$src" 2>/dev/null || printf '%s' "$src")"
    fi
    dir="$(cd -P -- "$(dirname -- "$src")/../.." 2>/dev/null && pwd -P)" || return 1
    printf '%s\n' "$dir"
}

nuri_init_xdg() {
    local home_dir="${HOME:-}"
    if [[ -z "$home_dir" ]]; then
        nuri_err "HOME is not set"
        return 1
    fi

    NURI_XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$home_dir/.config}"
    NURI_XDG_CACHE_HOME="${XDG_CACHE_HOME:-$home_dir/.cache}"
    NURI_XDG_STATE_HOME="${XDG_STATE_HOME:-$home_dir/.local/state}"

    NURI_STATE_DIR="${NURI_STATE_DIR:-$NURI_XDG_STATE_HOME/nuri}"
    NURI_CACHE_DIR="${NURI_CACHE_DIR:-$NURI_XDG_CACHE_HOME/nuri}"
    NURI_THEME_DIR="${NURI_THEME_DIR:-$NURI_CACHE_DIR/theme}"
    NURI_MODE_FILE="${NURI_MODE_FILE:-$NURI_STATE_DIR/mode.env}"
    NURI_REPO_ROOT="$(nuri_repo_root)" || return 1
}

# Safely parse allowlisted KEY=VALUE lines from mode.env without sourcing/eval.
# Existing environment variables take precedence over mode.env values.
nuri_load_mode_env() {
    local mode_file="${1:-${NURI_MODE_FILE:-}}"
    [[ -n "$mode_file" && -r "$mode_file" ]] || return 0

    local line key val
    local env_mode="${NURI_MODE:-}"
    local env_palette="${NURI_PALETTE:-}"
    local env_portals="${NURI_PORTALS_OPT_IN:-}"
    local env_theme="${NURI_THEME_NAME:-}"

    while IFS= read -r line || [[ -n "$line" ]]; do
        # Strip leading/trailing whitespace and skip comments/blank lines.
        line="${line#"${line%%[![:space:]]*}"}"
        line="${line%"${line##*[![:space:]]}"}"
        [[ -z "$line" || "$line" == \#* ]] && continue
        [[ "$line" == *=* ]] || continue

        key="${line%%=*}"
        val="${line#*=}"
        key="${key%"${key##*[![:space:]]}"}"
        val="${val#"${val%%[![:space:]]*}"}"

        # Strip one matching pair of single or double quotes.
        if [[ "$val" == \"*\" && ${#val} -ge 2 ]]; then
            val="${val#\"}"
            val="${val%\"}"
        elif [[ "$val" == \'*\' && ${#val} -ge 2 ]]; then
            val="${val#\'}"
            val="${val%\'}"
        fi

        case "$key" in
            NURI_MODE)
                if [[ -z "$env_mode" ]]; then
                    case "$val" in
                        isolated|primary) NURI_MODE="$val" ;;
                        *) nuri_warn "Ignoring invalid NURI_MODE in $mode_file: $val" ;;
                    esac
                fi
                ;;
            NURI_PALETTE)
                if [[ -z "$env_palette" ]]; then
                    case "$val" in
                        dark|light) NURI_PALETTE="$val" ;;
                        *) nuri_warn "Ignoring invalid NURI_PALETTE in $mode_file: $val" ;;
                    esac
                fi
                ;;
            NURI_PORTALS_OPT_IN)
                if [[ -z "$env_portals" ]]; then
                    case "$val" in
                        0|1|true|false) NURI_PORTALS_OPT_IN="$val" ;;
                        *) nuri_warn "Ignoring invalid NURI_PORTALS_OPT_IN in $mode_file: $val" ;;
                    esac
                fi
                ;;
            NURI_THEME_NAME)
                if [[ -z "$env_theme" ]]; then
                    if [[ "$val" =~ ^[A-Za-z0-9._-]+$ ]]; then
                        NURI_THEME_NAME="$val"
                    else
                        nuri_warn "Ignoring invalid NURI_THEME_NAME in $mode_file"
                    fi
                fi
                ;;
            *)
                # Ignore keys outside the allowlist.
                ;;
        esac
    done < "$mode_file"
}

nuri_resolve_context() {
    nuri_init_xdg || return 1
    nuri_load_mode_env "$NURI_MODE_FILE"

    if [[ -n "${NURI_MODE:-}" ]]; then
        case "$NURI_MODE" in
            isolated|primary) ;;
            *)
                nuri_err "Invalid NURI_MODE: $NURI_MODE (expected: isolated or primary)"
                return 2
                ;;
        esac
    else
        # Safe default: prefer isolated unless explicitly configured as primary.
        NURI_MODE="isolated"
    fi

    if [[ -z "${NURI_CONFIG_ROOT:-}" ]]; then
        case "$NURI_MODE" in
            isolated) NURI_CONFIG_ROOT="$NURI_XDG_CONFIG_HOME/nuri" ;;
            primary)  NURI_CONFIG_ROOT="$NURI_XDG_CONFIG_HOME" ;;
        esac
    fi
}

nuri_runtime_dir() {
    local dir="${XDG_RUNTIME_DIR:-}"
    if [[ "$dir" == /* && -d "$dir" && -w "$dir" && -O "$dir" ]]; then
        printf '%s\n' "$dir"
        return 0
    fi

    local uid="${UID:-$(id -u)}"
    dir="/tmp/nuri-runtime-${uid}"
    if ! mkdir -p -- "$dir" 2>/dev/null; then
        return 1
    fi
    chmod 700 -- "$dir" 2>/dev/null || return 1
    [[ -d "$dir" && -w "$dir" && -O "$dir" ]] || return 1
    printf '%s\n' "$dir"
}

# Run a command while holding a lock. Uses flock when available, otherwise falls
# back to an atomic mkdir lock directory.
# Usage: nuri_with_lock [--nonblock] <lock_name> <cmd> [args...]
nuri_with_lock() {
    local nonblock=0
    if [[ "${1:-}" == "--nonblock" ]]; then
        nonblock=1
        shift
    fi

    local lock_name="${1:-}"
    shift || true
    if [[ -z "$lock_name" || $# -eq 0 ]]; then
        nuri_err "nuri_with_lock: usage: nuri_with_lock [--nonblock] <name> <cmd> [args...]"
        return 2
    fi

    local safe_name="${lock_name//[^A-Za-z0-9._-]/_}"
    local rt_dir
    rt_dir="$(nuri_runtime_dir)" || {
        nuri_warn "Runtime dir unavailable; running '$safe_name' without lock"
        "$@"
        return $?
    }

    if nuri_has flock; then
        local lock_file="$rt_dir/nuri-${safe_name}.lock"
        local fd rc=0
        exec {fd}>"$lock_file"
        if (( nonblock == 1 )); then
            if ! flock -n "$fd"; then
                exec {fd}>&-
                return 75
            fi
        else
            flock -x "$fd"
        fi
        "$@" || rc=$?
        exec {fd}>&-
        return "$rc"
    fi

    # Fallback lock via atomic mkdir when flock is unavailable.
    local lock_dir="$rt_dir/nuri-${safe_name}.lockdir"
    local attempts=0
    while ! mkdir -- "$lock_dir" 2>/dev/null; do
        if (( nonblock == 1 )); then
            return 75
        fi
        attempts=$((attempts + 1))
        if (( attempts >= 100 )); then
            nuri_err "Timed out waiting for lock: $safe_name"
            return 75
        fi
        sleep 0.05
    done

    local rc=0
    "$@" || rc=$?
    rmdir -- "$lock_dir" 2>/dev/null || true
    return "$rc"
}

nuri_print_cmd() {
    local out=""
    local arg
    for arg in "$@"; do
        out+="$(printf '%q ' "$arg")"
    done
    printf '%s\n' "${out% }"
}
