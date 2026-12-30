# shellcheck shell=bash
# Nuri installer verification helper (read-only checks, source-only).

if [[ -n "${_NURI_VERIFY_LOADED:-}" ]]; then
    return 0
fi
_NURI_VERIFY_LOADED=1

verify_installation() {
    local repo_root="$1" _cache_home="$2" _state_home="$3"
    : "$_cache_home" "$_state_home"
    local failed=0

    ui_log "Running bash syntax check on scripts/ and installer/..."
    local f
    local -a sh_files=("$repo_root/install.sh")
    for f in "$repo_root"/installer/lib/*.sh "$repo_root"/scripts/*/*; do
        [[ -f "$f" ]] && sh_files+=("$f")
    done
    if bash -n "${sh_files[@]}"; then
        ui_ok "bash -n passed (${#sh_files[@]} files)"
    else
        ui_err "bash -n failed"
        failed=1
    fi

    ui_log "Checking executable bits under scripts/..."
    local exec_miss=0
    for f in "$repo_root"/scripts/*/*; do
        [[ -f "$f" ]] || continue
        [[ "$f" == "$repo_root/scripts/lib/"* ]] && continue
        if [[ ! -x "$f" ]]; then
            ui_warn "Script not executable: $f"
            exec_miss=1
        fi
    done
    if (( exec_miss == 0 )); then
        ui_ok "All non-library scripts are executable"
    else
        failed=1
    fi

    if nuri_has niri; then
        local tmp_dir=""
        tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/nuri-verify.XXXXXX")"
        if env NURI_CONFIG_ROOT="$repo_root/config" \
            NURI_CACHE_DIR="$tmp_dir/cache" \
            NURI_THEME_DIR="$tmp_dir/cache/theme" \
            NURI_STATE_DIR="$tmp_dir/state" \
            NURI_REPO_ROOT="$repo_root" \
            bash -c 'source "$1"; cfg="$(nuri_stage_niri)"; niri validate -c "$cfg"' _ "$repo_root/scripts/lib/common.sh" \
            >/dev/null 2>&1; then
            ui_ok "niri validate -c <staged> passed"
        else
            ui_err "niri validate -c <staged> failed"
            failed=1
        fi
        rm -rf -- "$tmp_dir"
    else
        ui_warn "niri not installed; skipped niri validate"
    fi

    if nuri_has jq; then
        if sed -E 's|^[[:space:]]*//.*$||' "$repo_root/config/waybar/config.jsonc" | jq -e . >/dev/null 2>&1; then
            ui_ok "waybar/config.jsonc valid JSON"
        else
            ui_err "waybar/config.jsonc invalid JSON"
            failed=1
        fi
        if jq -s -e 'length > 0' "$repo_root/config/wlogout/layout" >/dev/null 2>&1; then
            ui_ok "wlogout/layout valid JSON"
        else
            ui_err "wlogout/layout invalid JSON"
            failed=1
        fi
    else
        ui_warn "jq not installed; skipped JSON checks"
    fi

    local dl ll
    dl="$(find "$repo_root/themes/nuri-pastel/palettes/dark" -maxdepth 1 -type f -printf '%f\n' | sort)"
    ll="$(find "$repo_root/themes/nuri-pastel/palettes/light" -maxdepth 1 -type f -printf '%f\n' | sort)"
    if [[ "$dl" == "$ll" ]]; then
        ui_ok "Nuri Pastel dark/light palette parity OK"
    else
        ui_err "Nuri Pastel dark/light palette mismatch"
        failed=1
    fi

    if (( failed == 0 )); then
        ui_ok "Verification passed."
        return 0
    fi
    ui_err "Verification found errors."
    return 1
}
