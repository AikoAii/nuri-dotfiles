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

# Prepend Nuri repo script subdirectories to PATH without duplicating entries.
nuri_extend_path() {
    local root="${NURI_REPO_ROOT:-}"
    [[ -n "$root" && -d "$root/scripts" ]] || return 0

    local sub dir
    local -a subs=(theming system bluetooth network audio power session)
    for sub in "${subs[@]}"; do
        dir="$root/scripts/$sub"
        [[ -d "$dir" ]] || continue
        case ":${PATH:-}:" in
            *":$dir:"*) ;;
            *) PATH="$dir${PATH:+:$PATH}" ;;
        esac
    done
    export PATH
}

# Canonical 1:1 list of generated/fallback theme files in $NURI_THEME_DIR.
NURI_THEME_FILES=(
    colors.kdl
    waybar-colors.css
    mako-colors
    rofi-colors.rasi
    wlogout-colors.css
    swaylock-colors
    foot-colors.ini
    colors.env
)

# Ensure Nuri Pastel fallback theme files exist under $NURI_THEME_DIR by
# atomically copying from themes/nuri-pastel/palettes/<mode>/ (never overwrites
# already-generated files).
nuri_ensure_theme_baseline() {
    local theme_dir="${NURI_THEME_DIR:-}"
    local mode="${NURI_PALETTE:-dark}"
    case "$mode" in
        dark|light) ;;
        *) mode="dark" ;;
    esac

    [[ -n "$theme_dir" ]] || return 1
    local src_dir="${NURI_REPO_ROOT:-}/themes/nuri-pastel/palettes/$mode"
    if [[ ! -d "$src_dir" ]]; then
        nuri_err "Missing Nuri Pastel fallback palette directory: $src_dir"
        return 1
    fi

    mkdir -p -- "$theme_dir"

    local f tmp_f
    for f in "${NURI_THEME_FILES[@]}"; do
        if [[ ! -r "$theme_dir/$f" ]]; then
            if [[ ! -r "$src_dir/$f" ]]; then
                nuri_err "Missing fallback theme file: $src_dir/$f"
                return 1
            fi
            tmp_f="$(mktemp "$theme_dir/.${f}.XXXXXX")"
            cp -- "$src_dir/$f" "$tmp_f"
            mv -f -- "$tmp_f" "$theme_dir/$f"
        fi
    done
}

# Stage Niri KDL modules + resolved theme/local stubs into $NURI_CACHE_DIR/runtime/niri
# so no generated files or hardcoded ~ paths live inside the repository.
nuri_stage_niri() {
    local src_dir="$NURI_CONFIG_ROOT/niri"
    local stage_dir="$NURI_CACHE_DIR/runtime/niri"
    nuri_ensure_theme_baseline || return 1
    mkdir -p -- "$stage_dir"

    local f base
    for f in "$src_dir"/*.kdl; do
        [[ -e "$f" ]] || continue
        base="${f##*/}"
        [[ "$base" == "local.kdl" ]] && continue
        ln -sfn -- "$f" "$stage_dir/$base"
    done

    ln -sfn -- "$NURI_THEME_DIR/colors.kdl" "$stage_dir/colors.kdl"

    if [[ -r "$src_dir/local.kdl" ]]; then
        ln -sfn -- "$src_dir/local.kdl" "$stage_dir/local.kdl"
    elif [[ -n "${NURI_LOCAL_KDL:-}" && -r "${NURI_LOCAL_KDL}" ]]; then
        ln -sfn -- "$NURI_LOCAL_KDL" "$stage_dir/local.kdl"
    elif [[ ! -e "$stage_dir/local.kdl" || -L "$stage_dir/local.kdl" ]]; then
        rm -f -- "$stage_dir/local.kdl"
        printf '// Empty local override stub (copy local.kdl.example to local.kdl to customize)\n' > "$stage_dir/local.kdl"
    fi

    printf '%s\n' "$stage_dir/config.kdl"
}

# Stage Waybar config + style.css with sibling colors.css symlink.
nuri_stage_waybar() {
    local src_dir="$NURI_CONFIG_ROOT/waybar"
    local stage_dir="$NURI_CACHE_DIR/runtime/waybar"
    nuri_ensure_theme_baseline || return 1
    mkdir -p -- "$stage_dir"

    ln -sfn -- "$src_dir/config.jsonc" "$stage_dir/config.jsonc"
    ln -sfn -- "$src_dir/style.css" "$stage_dir/style.css"
    ln -sfn -- "$NURI_THEME_DIR/waybar-colors.css" "$stage_dir/colors.css"

    printf '%s\n' "$stage_dir"
}

# Stage Mako config by merging baseline/dynamic color lines ahead of section rules.
nuri_stage_mako() {
    local src_cfg="$NURI_CONFIG_ROOT/mako/config"
    local stage_dir="$NURI_CACHE_DIR/runtime/mako"
    local out_cfg="$stage_dir/config"
    local tmp_cfg
    nuri_ensure_theme_baseline || return 1
    mkdir -p -- "$stage_dir"

    tmp_cfg="$(mktemp "$stage_dir/.config.XXXXXX")"
    {
        cat -- "$NURI_THEME_DIR/mako-colors"
        printf '\n'
        cat -- "$src_cfg"
    } > "$tmp_cfg"
    mv -f -- "$tmp_cfg" "$out_cfg"
    printf '%s\n' "$out_cfg"
}

# Stage Rofi config + themes directory + resolved colors.rasi symlink.
nuri_stage_rofi() {
    local src_dir="$NURI_CONFIG_ROOT/rofi"
    local stage_dir="$NURI_CACHE_DIR/runtime/rofi"
    nuri_ensure_theme_baseline || return 1
    mkdir -p -- "$stage_dir/themes"

    ln -sfn -- "$src_dir/config.rasi" "$stage_dir/config.rasi"
    ln -sfn -- "$NURI_THEME_DIR/rofi-colors.rasi" "$stage_dir/colors.rasi"

    local f base
    if [[ -d "$src_dir/themes" ]]; then
        for f in "$src_dir/themes"/*.rasi; do
            [[ -e "$f" ]] || continue
            base="${f##*/}"
            ln -sfn -- "$f" "$stage_dir/themes/$base"
        done
    fi
    ln -sfn -- "$NURI_THEME_DIR/rofi-colors.rasi" "$stage_dir/themes/colors.rasi"

    printf '%s\n' "$stage_dir/config.rasi"
}

# Stage wlogout layout + style.css with sibling colors.css symlink.
nuri_stage_wlogout() {
    local src_dir="$NURI_CONFIG_ROOT/wlogout"
    local stage_dir="$NURI_CACHE_DIR/runtime/wlogout"
    nuri_ensure_theme_baseline || return 1
    mkdir -p -- "$stage_dir"

    ln -sfn -- "$src_dir/layout" "$stage_dir/layout"
    ln -sfn -- "$src_dir/style.css" "$stage_dir/style.css"
    ln -sfn -- "$NURI_THEME_DIR/wlogout-colors.css" "$stage_dir/colors.css"

    printf '%s\n' "$stage_dir"
}

# Stage swaylock config by merging colors + base config (standard swaylock has no include).
nuri_stage_swaylock() {
    local src_cfg="$NURI_CONFIG_ROOT/swaylock/config"
    local stage_dir="$NURI_CACHE_DIR/runtime/swaylock"
    local out_cfg="$stage_dir/config"
    local tmp_cfg
    nuri_ensure_theme_baseline || return 1
    mkdir -p -- "$stage_dir"

    tmp_cfg="$(mktemp "$stage_dir/.config.XXXXXX")"
    {
        cat -- "$NURI_THEME_DIR/swaylock-colors"
        printf '\n'
        cat -- "$src_cfg"
    } > "$tmp_cfg"
    mv -f -- "$tmp_cfg" "$out_cfg"
    printf '%s\n' "$out_cfg"
}

# Stage foot config with sibling colors.ini symlink so include=colors.ini resolves dynamically.
nuri_stage_foot() {
    local src_cfg="$NURI_CONFIG_ROOT/foot/foot.ini"
    local stage_dir="$NURI_CACHE_DIR/runtime/foot"
    nuri_ensure_theme_baseline || return 1
    mkdir -p -- "$stage_dir"

    ln -sfn -- "$src_cfg" "$stage_dir/foot.ini"
    ln -sfn -- "$NURI_THEME_DIR/foot-colors.ini" "$stage_dir/colors.ini"

    printf '%s\n' "$stage_dir/foot.ini"
}
