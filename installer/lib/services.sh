# shellcheck shell=bash
# Nuri installer dinit service guidance (STRICTLY opt-in, never auto-modifies).
# Source-only; zero side effects when sourced.

if [[ -n "${_NURI_SERVICES_LOADED:-}" ]]; then
    return 0
fi
_NURI_SERVICES_LOADED=1

services_show_boundary() {
    cat <<'EOF'
Service lifecycle boundary in Nuri:
  - User-session autostart (Niri spawn-at-startup):
      awww-daemon, waybar, mako, swayidle, polkit-gnome, cliphist watchers
  - System / user dinit services (managed explicitly by the user):
      seatd, turnstiled, dbus, connmand (or NetworkManager), tlp, ly, bluetoothd (optional)
EOF
}

services_offer_dinit() {
    local elevate="${1:-}"
    services_show_boundary

    if [[ "${NURI_DRY_RUN:-0}" == "1" ]]; then
        ui_log "[DRY-RUN] dinit service changes skipped."
        return 0
    fi
    if ! ui_is_tty; then
        ui_log "Non-interactive run: skipping all dinit service modifications."
        return 0
    fi
    if ! nuri_has dinitctl; then
        ui_warn "dinitctl not available; skipping service setup."
        return 0
    fi

    ui_warn "Service changes require explicit confirmation per action."
    local -a candidates=(tlp bluetoothd connmand seatd turnstiled ly)
    local svc
    for svc in "${candidates[@]}"; do
        if [[ ! -e "/etc/dinit.d/$svc" ]]; then
            continue
        fi
        if ui_ask_yn "Enable system dinit service '$svc'?" "n"; then
            local -a cmd=(dinitctl enable "$svc")
            [[ -n "$elevate" ]] && cmd=("$elevate" "${cmd[@]}")
            ui_log "Running: $(nuri_print_cmd "${cmd[@]}")"
            "${cmd[@]}" || ui_warn "Failed to enable service: $svc"
        fi
    done
}
