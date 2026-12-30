# shellcheck shell=bash
# Nuri interactive wizard (Steps 0–8, pure Bash, TTY-only, source-only).

if [[ -n "${_NURI_WIZARD_LOADED:-}" ]]; then
    return 0
fi
_NURI_WIZARD_LOADED=1

wizard_run() {
    local repo_root="$1" cfg_home="$2" cache_home="$3" state_home="$4"

    ui_banner "0/8" "Pre-flight Check"
    checks_run_preflight "$cfg_home" "$repo_root"

    ui_banner "1/8" "Main Action"
    ui_menu_select "Choose action" 1 \
        "Install Nuri dotfiles" \
        "Promote Isolated -> Primary" \
        "Verify repository & configs" \
        "Rollback from backup" \
        "Exit"
    local action_idx="$UI_CHOICE"
    case "$action_idx" in
        2)
            WIZ_ACTION="promote"
            ;;
        3)
            verify_installation "$repo_root" "$cache_home" "$state_home"
            return $?
            ;;
        4)
            local -a bks=()
            mapfile -t bks < <(deploy_list_backups "$state_home")
            if (( ${#bks[@]} == 0 )); then
                ui_warn "No backups available."
                return 1
            fi
            ui_menu_select "Choose backup to restore" 1 "${bks[@]}"
            deploy_rollback "$state_home" "$cfg_home" "$cache_home" "${bks[$((UI_CHOICE - 1))]}"
            return $?
            ;;
        5)
            ui_log "Cancelled."
            return 0
            ;;
        *)
            WIZ_ACTION="install"
            ;;
    esac

    local mode="isolated"
    if [[ "$WIZ_ACTION" == "promote" ]]; then
        mode="primary"
    else
        ui_banner "2/8" "Placement Mode"
        local iso_label="Isolated (~/.config/nuri only)"
        (( NURI_EXISTING_HYPR == 1 || NURI_EXISTING_NIRI == 1 )) && iso_label+=" [RECOMMENDED]"
        ui_menu_select "Select deployment mode" 1 \
            "$iso_label" \
            "Primary (standard XDG layout under $cfg_home)"
        [[ "$UI_CHOICE" == "2" ]] && mode="primary"
    fi

    ui_banner "3/8" "Optional Modules (default OFF for nvim/lazygit/portal)"
    # shellcheck disable=SC2034
    local -a opt_labels=(
        "CLI/TUI configs (foot, fish, starship, yazi)"
        "Neovim minimal config (opt-in)"
        "Lazygit minimal config (opt-in)"
        "xdg-desktop-portal/niri-portals.conf (opt-in)"
    )
    local -a opt_states=(0 0 0 0)
    [[ "$mode" == "primary" ]] && opt_states[0]=1
    ui_menu_multi_toggle opt_labels opt_states "Toggle optional modules:"
    local with_cli="${opt_states[0]}"
    local with_nvim="${opt_states[1]}"
    local with_lazygit="${opt_states[2]}"
    local with_portal="${opt_states[3]}"

    ui_banner "4/8" "Initial Nuri Pastel Palette"
    ui_menu_select "Choose fallback palette" 1 "Dark" "Light"
    local palette="dark"
    [[ "$UI_CHOICE" == "2" ]] && palette="light"

    ui_banner "5/8" "Packages (Optional)"
    ui_menu_select "Package installation" 3 \
        "Install Core + CLI/TUI official repo packages" \
        "Install Core official repo packages only" \
        "Skip packages (dotfiles only)"
    local pkg_choice="$UI_CHOICE"

    ui_banner "6/8" "dinit Services"
    local do_services=0
    if [[ "$mode" == "isolated" ]]; then
        ui_log "Locked off in Isolated mode."
    else
        services_show_boundary
        if ui_ask_yn "Review and optionally enable system dinit services?" "n"; then
            do_services=1
        fi
    fi

    ui_banner "7/8" "Plan Summary"
    printf '  Mode       : %s\n' "$mode"
    printf '  Palette    : %s\n' "$palette"
    printf '  CLI/TUI    : %s\n' "$with_cli"
    printf '  Neovim     : %s\n' "$with_nvim"
    printf '  Lazygit    : %s\n' "$with_lazygit"
    printf '  Portal     : %s\n' "$with_portal"
    printf '  Packages   : choice %s\n' "$pkg_choice"
    printf '  Services   : %s\n' "$do_services"

    ui_menu_select "Proceed?" 3 "Execute" "Dry-run preview" "Cancel"
    case "$UI_CHOICE" in
        2) export NURI_DRY_RUN=1 ;;
        3) ui_log "Aborted."; return 0 ;;
    esac

    ui_banner "8/8" "Executing"
    if [[ "$pkg_choice" == "1" || "$pkg_choice" == "2" ]]; then
        pkg_install_repo_list "$repo_root/installer/packages/core-repo.list" "core-repo.list" "$NURI_ELEVATE_CMD" || true
        if [[ "$pkg_choice" == "1" ]]; then
            pkg_install_repo_list "$repo_root/installer/packages/cli-tui-repo.list" "cli-tui-repo.list" "$NURI_ELEVATE_CMD" || true
        fi
        if ui_ask_yn "Also attempt optional external/AUR packages?" "n"; then
            pkg_install_aur_list "$repo_root/installer/packages/external-aur.list"
        fi
    fi

    if [[ "$mode" == "isolated" ]]; then
        deploy_isolated "$repo_root" "$cfg_home" "$cache_home" "$state_home" "$palette" "$with_portal"
    else
        deploy_primary "$repo_root" "$cfg_home" "$cache_home" "$state_home" \
            "$palette" "$with_cli" "$with_nvim" "$with_lazygit" "$with_portal"
    fi

    if (( do_services == 1 )); then
        services_offer_dinit "$NURI_ELEVATE_CMD"
    fi

    verify_installation "$repo_root" "$cache_home" "$state_home" || true
}
