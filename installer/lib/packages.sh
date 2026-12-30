# shellcheck shell=bash
# Nuri installer package list parser and pacman/AUR runner (source-only, no side effects).

if [[ -n "${_NURI_PACKAGES_LOADED:-}" ]]; then
    return 0
fi
_NURI_PACKAGES_LOADED=1

# Read clean package names from a *.list file (ignore blank lines & # comments).
pkg_parse_list() {
    local list_file="$1"
    [[ -r "$list_file" ]] || return 1

    local line
    while IFS= read -r line || [[ -n "$line" ]]; do
        line="${line%%#*}"
        line="${line#"${line%%[![:space:]]*}"}"
        line="${line%"${line##*[![:space:]]}"}"
        [[ -z "$line" ]] && continue
        # Reject suspicious tokens.
        if [[ "$line" =~ ^[A-Za-z0-9@._+-]+$ ]]; then
            printf '%s\n' "$line"
        else
            ui_warn "Skipping invalid package entry in $list_file: $line"
        fi
    done < "$list_file"
}

pkg_detect_aur_helper() {
    if nuri_has paru; then
        printf 'paru\n'
    elif nuri_has yay; then
        printf 'yay\n'
    else
        printf '\n'
    fi
}

pkg_install_repo_list() {
    local list_file="$1" label="$2" elevate="${3:-}"
    local -a pkgs=()
    mapfile -t pkgs < <(pkg_parse_list "$list_file")

    if (( ${#pkgs[@]} == 0 )); then
        ui_log "No packages to install from $label."
        return 0
    fi

    if ! nuri_has pacman; then
        ui_warn "pacman not found; skipping $label."
        return 0
    fi

    local -a cmd=()
    if [[ -n "$elevate" ]]; then
        cmd=("$elevate" pacman -S --needed "${pkgs[@]}")
    else
        cmd=(pacman -S --needed "${pkgs[@]}")
    fi

    ui_log "Planned command for $label (${#pkgs[@]} packages):"
    printf '  %s\n' "$(nuri_print_cmd "${cmd[@]}")"

    if [[ "${NURI_DRY_RUN:-0}" == "1" ]]; then
        ui_log "[DRY-RUN] Skipping package installation."
        return 0
    fi

    if [[ -z "$elevate" ]] && (( ${UID:-$(id -u)} != 0 )); then
        ui_warn "No doas/sudo available to run pacman; skipping $label."
        return 1
    fi

    "${cmd[@]}"
}

pkg_install_aur_list() {
    local list_file="$1"
    local -a pkgs=()
    mapfile -t pkgs < <(pkg_parse_list "$list_file")
    (( ${#pkgs[@]} > 0 )) || return 0

    local helper
    helper="$(pkg_detect_aur_helper)"
    if [[ -z "$helper" ]]; then
        ui_warn "No AUR helper (paru/yay) found; skipping optional AUR packages: ${pkgs[*]}"
        return 0
    fi

    local -a cmd=("$helper" -S --needed "${pkgs[@]}")
    ui_log "Planned optional AUR command (${#pkgs[@]} packages):"
    printf '  %s\n' "$(nuri_print_cmd "${cmd[@]}")"

    if [[ "${NURI_DRY_RUN:-0}" == "1" ]]; then
        ui_log "[DRY-RUN] Skipping AUR package installation."
        return 0
    fi

    # Never fail the entire installer if an optional AUR package fails.
    if ! "${cmd[@]}"; then
        ui_warn "One or more optional AUR packages failed; core installation continues."
    fi
    return 0
}
