# shellcheck shell=bash
# Nuri installer pre-flight checks (read-only, source-only, no side effects).

if [[ -n "${_NURI_CHECKS_LOADED:-}" ]]; then
    return 0
fi
_NURI_CHECKS_LOADED=1

NURI_ELEVATE_CMD=""
NURI_OS_ID="unknown"
NURI_INIT_NAME="unknown"
NURI_EXISTING_NIRI=0
NURI_EXISTING_NURI=0
NURI_EXISTING_HYPR=0
NURI_POWER_CONFLICT=0

checks_detect_platform() {
    NURI_OS_ID="unknown"
    if [[ -r /etc/os-release ]]; then
        local line
        while IFS= read -r line || [[ -n "$line" ]]; do
            if [[ "$line" == ID=* ]]; then
                NURI_OS_ID="${line#ID=}"
                NURI_OS_ID="${NURI_OS_ID//\"/}"
                break
            fi
        done < /etc/os-release
    fi

    NURI_INIT_NAME="unknown"
    if [[ -r /proc/1/comm ]]; then
        IFS= read -r NURI_INIT_NAME < /proc/1/comm || true
    fi
}

checks_detect_elevation() {
    NURI_ELEVATE_CMD=""
    if (( ${UID:-$(id -u)} == 0 )); then
        NURI_ELEVATE_CMD=""
    elif nuri_has doas; then
        NURI_ELEVATE_CMD="doas"
    elif nuri_has sudo; then
        NURI_ELEVATE_CMD="sudo"
    fi
}

checks_detect_existing() {
    local cfg_home="$1" repo_root="$2"
    NURI_EXISTING_NIRI=0
    NURI_EXISTING_NURI=0
    NURI_EXISTING_HYPR=0

    [[ -e "$cfg_home/hypr" || -L "$cfg_home/hypr" ]] && NURI_EXISTING_HYPR=1

    if [[ -e "$cfg_home/niri" || -L "$cfg_home/niri" ]]; then
        local tgt=""
        if [[ -L "$cfg_home/niri" ]]; then
            tgt="$(readlink -f -- "$cfg_home/niri" 2>/dev/null || true)"
        fi
        if [[ "$tgt" == "$repo_root"* ]]; then
            NURI_EXISTING_NIRI=2 # Nuri-managed symlink
        else
            NURI_EXISTING_NIRI=1 # External/existing
        fi
    fi

    if [[ -e "$cfg_home/nuri" || -L "$cfg_home/nuri" ]]; then
        local tgt=""
        if [[ -L "$cfg_home/nuri" ]]; then
            tgt="$(readlink -f -- "$cfg_home/nuri" 2>/dev/null || true)"
        fi
        if [[ "$tgt" == "$repo_root"* ]]; then
            NURI_EXISTING_NURI=2 # Nuri-managed symlink
        else
            NURI_EXISTING_NURI=1 # External/existing
        fi
    fi
}

checks_detect_conflicts() {
    NURI_POWER_CONFLICT=0
    if nuri_has tlp && nuri_has powerprofilesctl; then
        NURI_POWER_CONFLICT=1
    fi
}

checks_run_preflight() {
    local cfg_home="$1" repo_root="$2"
    checks_detect_platform
    checks_detect_elevation
    checks_detect_existing "$cfg_home" "$repo_root"
    checks_detect_conflicts

    ui_log "OS: $NURI_OS_ID | PID1/init: $NURI_INIT_NAME"
    if [[ "$NURI_OS_ID" != "artix" || "$NURI_INIT_NAME" != "dinit" ]]; then
        ui_warn "Target platform is Artix Linux + dinit (detected: $NURI_OS_ID / $NURI_INIT_NAME)."
    fi
    if (( NURI_EXISTING_HYPR == 1 )); then
        ui_log "Existing Hyprland config detected — Isolated mode is recommended."
    fi
    if (( NURI_EXISTING_NIRI == 1 )); then
        ui_warn "Existing non-Nuri $cfg_home/niri detected (will be backed up before Primary deploy)."
    elif (( NURI_EXISTING_NIRI == 2 )); then
        ui_ok "$cfg_home/niri is already managed by Nuri."
    fi
    if (( NURI_EXISTING_NURI == 1 )); then
        ui_warn "Existing non-Nuri $cfg_home/nuri detected (will be backed up before overwriting)."
    elif (( NURI_EXISTING_NURI == 2 )); then
        ui_ok "$cfg_home/nuri is already managed by Nuri."
    fi
    if (( NURI_POWER_CONFLICT == 1 )); then
        ui_warn "Both tlp and power-profiles-daemon detected; avoid enabling both."
    fi
    if [[ -n "$NURI_ELEVATE_CMD" ]]; then
        ui_log "Privilege helper available: $NURI_ELEVATE_CMD (never called silently)"
    elif (( ${UID:-$(id -u)} == 0 )); then
        ui_warn "Running directly as root is discouraged for dotfiles deployment."
    else
        ui_log "No privilege helper (doas/sudo) found; package/service changes unavailable."
    fi
}
