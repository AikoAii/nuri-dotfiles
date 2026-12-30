# shellcheck shell=bash
# Nuri installer deployment, hard allowlist, backup manifest, and rollback engine.
# Source-only; zero side effects when sourced.

if [[ -n "${_NURI_DEPLOY_LOADED:-}" ]]; then
    return 0
fi
_NURI_DEPLOY_LOADED=1

DEPLOY_BACKUP_ID=""
DEPLOY_BACKUP_DIR=""
DEPLOY_MANIFEST=""
DEPLOY_HAS_ENTRIES=0

# Return 0 if path is strictly free of '..' segments and located under allowed roots.
deploy_path_is_safe() {
    local p="$1"
    shift
    [[ "$p" == /* ]] || return 1
    case "$p" in
        */../*|*/..|..) return 1 ;;
    esac
    local root
    for root in "$@"; do
        [[ -n "$root" ]] || continue
        local clean_root="${root%/}"
        if [[ "$p" == "$clean_root" || "$p" == "$clean_root/"* ]]; then
            return 0
        fi
    done
    return 1
}

# Hard allowlist enforced in isolated mode.
deploy_check_isolated_allowlist() {
    local dst="$1" cfg_home="$2" cache_home="$3" state_home="$4" with_portal="${5:-0}"
    local -a allowed=(
        "$cfg_home/nuri"
        "$cache_home/nuri"
        "$state_home/nuri"
    )
    if (( with_portal == 1 )); then
        allowed+=("$cfg_home/xdg-desktop-portal/niri-portals.conf")
    fi
    if ! deploy_path_is_safe "$dst" "${allowed[@]}"; then
        ui_err "Isolated allowlist blocked write outside permitted paths: $dst"
        return 1
    fi
}

deploy_init_backup() {
    local state_home="$1"
    DEPLOY_BACKUP_ID="$(date +'%Y%m%d-%H%M%S')"
    DEPLOY_BACKUP_DIR="$state_home/nuri/backups/$DEPLOY_BACKUP_ID"
    DEPLOY_MANIFEST="$DEPLOY_BACKUP_DIR/manifest.log"
    DEPLOY_HAS_ENTRIES=0
}

deploy_ensure_backup_dir() {
    if [[ "${NURI_DRY_RUN:-0}" == "1" ]]; then
        return 0
    fi
    mkdir -p -- "$DEPLOY_BACKUP_DIR/files"
    if [[ ! -e "$DEPLOY_MANIFEST" ]]; then
        : > "$DEPLOY_MANIFEST"
    fi
}

deploy_record() {
    local kind="$1" dst="$2" meta="$3"
    DEPLOY_HAS_ENTRIES=1
    if [[ "${NURI_DRY_RUN:-0}" == "1" ]]; then
        return 0
    fi
    deploy_ensure_backup_dir
    printf '%s|%s|%s\n' "$kind" "$dst" "$meta" >> "$DEPLOY_MANIFEST"
}

# Remove empty backup dir if nothing actually needed backing up or recording.
deploy_finalize_backup() {
    if [[ "${NURI_DRY_RUN:-0}" == "1" ]]; then
        return 0
    fi
    if (( DEPLOY_HAS_ENTRIES == 0 )) && [[ -d "$DEPLOY_BACKUP_DIR" ]]; then
        rm -rf -- "$DEPLOY_BACKUP_DIR"
    fi
}

# Idempotent symlink deployer with automatic backup of non-Nuri files/dirs/links.
deploy_symlink() {
    local src="$1" dst="$2" repo_root="$3"
    local mode="$4" cfg_home="$5" cache_home="$6" state_home="$7" with_portal="${8:-0}"

    if [[ ! -e "$src" ]]; then
        ui_warn "Skipping missing source: $src"
        return 0
    fi

    if [[ "$mode" == "isolated" ]]; then
        deploy_check_isolated_allowlist "$dst" "$cfg_home" "$cache_home" "$state_home" "$with_portal" || return 1
    else
        deploy_path_is_safe "$dst" "$cfg_home" "$cache_home" "$state_home" "${HOME:-}" || {
            ui_err "Unsafe destination path refused: $dst"
            return 1
        }
    fi

    local abs_src abs_dst_target
    abs_src="$(readlink -f -- "$src" 2>/dev/null || printf '%s' "$src")"

    # Idempotency check: skip if dst already points to the exact same Nuri source.
    if [[ -L "$dst" ]]; then
        abs_dst_target="$(readlink -f -- "$dst" 2>/dev/null || true)"
        if [[ "$abs_dst_target" == "$abs_src" ]]; then
            ui_log "Unchanged (already linked): $dst"
            return 0
        fi
        local old_link
        old_link="$(readlink -- "$dst")"
        if [[ "${NURI_DRY_RUN:-0}" == "1" ]]; then
            printf '[DRY-RUN] backup symlink %s (-> %s) and relink -> %s\n' "$dst" "$old_link" "$src"
            return 0
        fi
        deploy_record "LINK_REPL" "$dst" "$old_link"
        rm -f -- "$dst"
        mkdir -p -- "$(dirname -- "$dst")"
        ln -s -- "$src" "$dst"
        ui_ok "Relinked: $dst -> $src"
        return 0
    fi

    if [[ -e "$dst" ]]; then
        # Existing non-Nuri file or directory — back it up safely before replacing.
        local rel_name=""
        rel_name="files/$(printf '%s' "${dst#/}" | tr '/' '_')"
        if [[ "${NURI_DRY_RUN:-0}" == "1" ]]; then
            printf '[DRY-RUN] backup %s -> %s/%s and link -> %s\n' "$dst" "$DEPLOY_BACKUP_DIR" "$rel_name" "$src"
            return 0
        fi
        deploy_ensure_backup_dir
        mv -- "$dst" "$DEPLOY_BACKUP_DIR/$rel_name"
        deploy_record "FILE_REPL" "$dst" "$rel_name"
        mkdir -p -- "$(dirname -- "$dst")"
        ln -s -- "$src" "$dst"
        ui_ok "Backed up & linked: $dst -> $src"
        return 0
    fi

    if [[ "${NURI_DRY_RUN:-0}" == "1" ]]; then
        printf '[DRY-RUN] link %s -> %s\n' "$dst" "$src"
        return 0
    fi
    deploy_record "LINK_NEW" "$dst" "NONE"
    mkdir -p -- "$(dirname -- "$dst")"
    ln -s -- "$src" "$dst"
    ui_ok "Linked: $dst -> $src"
}

deploy_write_mode_env() {
    local mode="$1" repo_root="$2" palette="$3" with_portal="$4" state_home="$5"
    local mode_file="$state_home/nuri/mode.env"
    local desired=""
    printf -v desired 'NURI_MODE=%s\nNURI_PALETTE=%s\nNURI_PORTALS_OPT_IN=%s\nNURI_REPO_ROOT=%s\n' \
        "$mode" "$palette" "$with_portal" "$repo_root"

    if [[ -r "$mode_file" ]] && [[ "$(cat -- "$mode_file")"$'\n' == "$desired" ]]; then
        ui_log "Unchanged (mode state): $mode_file ($mode)"
        return 0
    fi

    if [[ "${NURI_DRY_RUN:-0}" == "1" ]]; then
        printf '[DRY-RUN] write %s (NURI_MODE=%s, NURI_PALETTE=%s, NURI_PORTALS_OPT_IN=%d)\n' \
            "$mode_file" "$mode" "$palette" "$with_portal"
        return 0
    fi

    mkdir -p -- "$state_home/nuri"
    if [[ -r "$mode_file" ]]; then
        local rel_name="files/mode.env.prev"
        deploy_ensure_backup_dir
        cp -- "$mode_file" "$DEPLOY_BACKUP_DIR/$rel_name"
        deploy_record "STATE_PREV" "$mode_file" "$rel_name"
    else
        deploy_record "STATE_PREV" "$mode_file" "NONE"
    fi

    local tmp
    tmp="$(mktemp "$state_home/nuri/.mode.env.XXXXXX")"
    printf '%s' "$desired" > "$tmp"
    mv -f -- "$tmp" "$mode_file"
    ui_ok "Updated mode state: $mode_file ($mode)"
}

deploy_isolated() {
    local repo_root="$1" cfg_home="$2" cache_home="$3" state_home="$4"
    local palette="$5" with_portal="$6"

    deploy_init_backup "$state_home"
    deploy_symlink "$repo_root/config" "$cfg_home/nuri" "$repo_root" \
        "isolated" "$cfg_home" "$cache_home" "$state_home" "$with_portal"

    if (( with_portal == 1 )); then
        deploy_symlink "$repo_root/config/xdg-desktop-portal/niri-portals.conf" \
            "$cfg_home/xdg-desktop-portal/niri-portals.conf" "$repo_root" \
            "isolated" "$cfg_home" "$cache_home" "$state_home" "$with_portal"
    fi

    deploy_write_mode_env "isolated" "$repo_root" "$palette" "$with_portal" "$state_home"
    deploy_finalize_backup
}

deploy_primary() {
    local repo_root="$1" cfg_home="$2" cache_home="$3" state_home="$4"
    local palette="$5" with_cli="$6" with_nvim="$7" with_lazygit="$8" with_portal="$9"
    local home_dir="${HOME:-}"
    local bin_dir="$home_dir/.local/bin"

    deploy_init_backup "$state_home"

    local -a core_mods=(niri waybar mako rofi swaylock swayidle wlogout wallust)
    local mod
    for mod in "${core_mods[@]}"; do
        deploy_symlink "$repo_root/config/$mod" "$cfg_home/$mod" "$repo_root" \
            "primary" "$cfg_home" "$cache_home" "$state_home" "$with_portal"
    done

    if (( with_cli == 1 )); then
        deploy_symlink "$repo_root/config/foot" "$cfg_home/foot" "$repo_root" \
            "primary" "$cfg_home" "$cache_home" "$state_home" "$with_portal"
        deploy_symlink "$repo_root/config/fish" "$cfg_home/fish" "$repo_root" \
            "primary" "$cfg_home" "$cache_home" "$state_home" "$with_portal"
        deploy_symlink "$repo_root/config/yazi" "$cfg_home/yazi" "$repo_root" \
            "primary" "$cfg_home" "$cache_home" "$state_home" "$with_portal"
        deploy_symlink "$repo_root/config/starship/starship.toml" "$cfg_home/starship.toml" "$repo_root" \
            "primary" "$cfg_home" "$cache_home" "$state_home" "$with_portal"
    fi

    if (( with_nvim == 1 )); then
        deploy_symlink "$repo_root/config/nvim" "$cfg_home/nvim" "$repo_root" \
            "primary" "$cfg_home" "$cache_home" "$state_home" "$with_portal"
    fi

    if (( with_lazygit == 1 )); then
        deploy_symlink "$repo_root/config/lazygit" "$cfg_home/lazygit" "$repo_root" \
            "primary" "$cfg_home" "$cache_home" "$state_home" "$with_portal"
    fi

    if (( with_portal == 1 )); then
        deploy_symlink "$repo_root/config/xdg-desktop-portal/niri-portals.conf" \
            "$cfg_home/xdg-desktop-portal/niri-portals.conf" "$repo_root" \
            "primary" "$cfg_home" "$cache_home" "$state_home" "$with_portal"
    fi

    # Link Nuri CLI wrappers into ~/.local/bin.
    local s
    for s in "$repo_root"/scripts/*/*; do
        [[ -f "$s" && -x "$s" ]] || continue
        deploy_symlink "$s" "$bin_dir/${s##*/}" "$repo_root" \
            "primary" "$cfg_home" "$cache_home" "$state_home" "$with_portal"
    done

    deploy_write_mode_env "primary" "$repo_root" "$palette" "$with_portal" "$state_home"
    deploy_finalize_backup
}

deploy_list_backups() {
    local bdir="$1/nuri/backups"
    [[ -d "$bdir" ]] || return 0
    local d
    for d in "$bdir"/*; do
        [[ -d "$d" && -r "$d/manifest.log" ]] && printf '%s\n' "${d##*/}"
    done | sort -r
}

deploy_rollback() {
    local state_home="$1" cfg_home="$2" cache_home="$3" req_id="${4:-}"
    local bdir="$state_home/nuri/backups"
    local backup_id="$req_id"

    if [[ -z "$backup_id" ]]; then
        backup_id="$(deploy_list_backups "$state_home" | head -n 1 || true)"
    fi
    if [[ -z "$backup_id" ]]; then
        ui_warn "No backup manifest found in $bdir."
        return 1
    fi
    if [[ "$backup_id" == */* || "$backup_id" == ".." ]]; then
        ui_err "Invalid backup ID: $backup_id"
        return 2
    fi

    local target_dir="$bdir/$backup_id"
    local manifest="$target_dir/manifest.log"
    if [[ ! -r "$manifest" ]]; then
        ui_err "Manifest not found: $manifest"
        return 1
    fi

    ui_log "Rolling back from manifest: $backup_id"

    local -a lines=()
    mapfile -t lines < "$manifest"
    local i line kind dst meta
    local -a safe_roots=("${HOME:-}" "$cfg_home" "$cache_home" "$state_home")

    for (( i = ${#lines[@]} - 1; i >= 0; i-- )); do
        line="${lines[$i]}"
        [[ -z "$line" ]] && continue
        IFS='|' read -r kind dst meta <<< "$line"

        if ! deploy_path_is_safe "$dst" "${safe_roots[@]}"; then
            ui_err "Rollback refused unsafe path in manifest: $dst"
            return 1
        fi

        if [[ "${NURI_DRY_RUN:-0}" == "1" ]]; then
            printf '[DRY-RUN] rollback %s %s (%s)\n' "$kind" "$dst" "$meta"
            continue
        fi

        case "$kind" in
            LINK_NEW)
                if [[ -L "$dst" ]]; then
                    rm -f -- "$dst"
                    ui_ok "Removed link: $dst"
                fi
                ;;
            LINK_REPL)
                rm -f -- "$dst"
                mkdir -p -- "$(dirname -- "$dst")"
                ln -s -- "$meta" "$dst"
                ui_ok "Restored symlink: $dst -> $meta"
                ;;
            FILE_REPL)
                local saved="$target_dir/$meta"
                if [[ ! -e "$saved" && ! -L "$saved" ]]; then
                    ui_err "Backup payload missing: $saved"
                    return 1
                fi
                rm -rf -- "$dst"
                mkdir -p -- "$(dirname -- "$dst")"
                mv -- "$saved" "$dst"
                ui_ok "Restored original: $dst"
                ;;
            STATE_PREV)
                if [[ "$meta" == "NONE" ]]; then
                    rm -f -- "$dst"
                    ui_ok "Removed state file: $dst"
                else
                    local saved_state="$target_dir/$meta"
                    if [[ -r "$saved_state" ]]; then
                        mkdir -p -- "$(dirname -- "$dst")"
                        mv -f -- "$saved_state" "$dst"
                        ui_ok "Restored state file: $dst"
                    fi
                fi
                ;;
            *)
                ui_warn "Unknown manifest action ignored: $kind"
                ;;
        esac
    done

    if [[ "${NURI_DRY_RUN:-0}" != "1" ]]; then
        rm -rf -- "$target_dir"
        ui_ok "Rollback complete for $backup_id."
    fi
}
