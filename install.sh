#!/usr/bin/env bash
set -euo pipefail

_script_path="${BASH_SOURCE[0]}"
if command -v readlink >/dev/null 2>&1; then
    _script_path="$(readlink -f -- "$_script_path" 2>/dev/null || printf '%s' "$_script_path")"
fi
_repo_root="$(cd -P -- "$(dirname -- "$_script_path")" && pwd -P)"

# shellcheck source-path=SCRIPTDIR source=scripts/lib/common.sh
source "$_repo_root/scripts/lib/common.sh"
# shellcheck source-path=SCRIPTDIR source=installer/lib/ui.sh
source "$_repo_root/installer/lib/ui.sh"
# shellcheck source-path=SCRIPTDIR source=installer/lib/checks.sh
source "$_repo_root/installer/lib/checks.sh"
# shellcheck source-path=SCRIPTDIR source=installer/lib/packages.sh
source "$_repo_root/installer/lib/packages.sh"
# shellcheck source-path=SCRIPTDIR source=installer/lib/deploy.sh
source "$_repo_root/installer/lib/deploy.sh"
# shellcheck source-path=SCRIPTDIR source=installer/lib/services.sh
source "$_repo_root/installer/lib/services.sh"
# shellcheck source-path=SCRIPTDIR source=installer/lib/verify.sh
source "$_repo_root/installer/lib/verify.sh"
# shellcheck source-path=SCRIPTDIR source=installer/lib/wizard.sh
source "$_repo_root/installer/lib/wizard.sh"

usage() {
    cat <<'EOF'
Usage: ./install.sh [OPTIONS]

Pure Bash installer for Nuri dotfiles (Artix Linux + dinit + Niri).
When invoked without mode flags on an interactive TTY, launches Wizard (Steps 0–8).

Modes:
  --isolated                Deploy only into $XDG_CONFIG_HOME/nuri (hard allowlist)
  --primary                 Deploy standard XDG symlinks under $XDG_CONFIG_HOME
  --promote                 Promote isolated setup to primary layout
  --rollback [manifest-id]  Restore files from backup manifest (latest if omitted)
  --verify                  Run read-only syntax, Niri config, JSON, and parity checks

Options:
  --with-cli                Include foot, fish, starship, yazi (primary mode)
  --with-nvim               Include minimal opt-in Neovim config
  --with-lazygit            Include minimal opt-in Lazygit config
  --with-portal             Include xdg-desktop-portal/niri-portals.conf
  --palette <dark|light>    Initial Nuri Pastel fallback palette (default: dark)
  --skip-packages           Skip all pacman/AUR package installation
  --skip-services           Skip all dinit service changes
  --dry-run                 Simulate actions without modifying disk/packages/services
  --yes                     Allow non-interactive execution with an explicit mode flag
  --no-color                Disable ANSI colors
  -h, --help                Show this help
EOF
}

mode=""
rollback_id=""
with_cli=0
with_nvim=0
with_lazygit=0
with_portal=0
palette="dark"
skip_packages=0
skip_services=0
assume_yes=0
export NURI_DRY_RUN="${NURI_DRY_RUN:-0}"

while (( $# > 0 )); do
    case "$1" in
        --isolated)      mode="isolated"; shift ;;
        --primary)       mode="primary"; shift ;;
        --promote)       mode="promote"; shift ;;
        --verify)        mode="verify"; shift ;;
        --rollback)
            mode="rollback"
            if (( $# >= 2 )) && [[ "$2" != -* ]]; then
                rollback_id="$2"
                shift 2
            else
                shift
            fi
            ;;
        --with-cli)      with_cli=1; shift ;;
        --with-nvim)     with_nvim=1; shift ;;
        --with-lazygit)  with_lazygit=1; shift ;;
        --with-portal)   with_portal=1; shift ;;
        --palette)
            (( $# >= 2 )) || { ui_err "--palette requires dark or light"; exit 2; }
            palette="$2"
            shift 2
            ;;
        --skip-packages) skip_packages=1; shift ;;
        --skip-services) skip_services=1; shift ;;
        --dry-run)       export NURI_DRY_RUN=1; shift ;;
        --yes)           assume_yes=1; shift ;;
        --no-color)      export NURI_NO_COLOR=1; shift ;;
        -h|--help)       usage; exit 0 ;;
        *)
            ui_err "Unknown option: $1"
            usage >&2
            exit 2
            ;;
    esac
done

case "$palette" in
    dark|light) ;;
    *) ui_err "Invalid palette: $palette (expected: dark or light)"; exit 2 ;;
esac

nuri_init_xdg
NURI_REPO_ROOT="$_repo_root"

if [[ -z "$mode" ]]; then
    if ui_is_tty; then
        wizard_run "$NURI_REPO_ROOT" "$NURI_XDG_CONFIG_HOME" "$NURI_XDG_CACHE_HOME" "$NURI_XDG_STATE_HOME"
        exit $?
    fi
    ui_err "Non-interactive environment detected without an explicit mode flag."
    usage >&2
    exit 2
fi

if (( assume_yes == 0 )) && ! ui_is_tty && [[ "$mode" != "verify" && "$NURI_DRY_RUN" != "1" ]]; then
    ui_log "Running '$mode' non-interactively (packages/services remain opt-in unless confirmed on TTY)."
fi

case "$mode" in
    verify)
        verify_installation "$NURI_REPO_ROOT" "$NURI_XDG_CACHE_HOME" "$NURI_XDG_STATE_HOME"
        ;;
    rollback)
        deploy_rollback "$NURI_XDG_STATE_HOME" "$NURI_XDG_CONFIG_HOME" "$NURI_XDG_CACHE_HOME" "$rollback_id"
        ;;
    isolated)
        checks_run_preflight "$NURI_XDG_CONFIG_HOME" "$NURI_REPO_ROOT"
        if (( skip_packages == 0 )) && ui_is_tty && (( assume_yes == 0 )); then
            if ui_ask_yn "Install core official packages from core-repo.list?" "n"; then
                pkg_install_repo_list "$NURI_REPO_ROOT/installer/packages/core-repo.list" "core-repo.list" "$NURI_ELEVATE_CMD" || true
            fi
        fi
        deploy_isolated "$NURI_REPO_ROOT" "$NURI_XDG_CONFIG_HOME" "$NURI_XDG_CACHE_HOME" "$NURI_XDG_STATE_HOME" \
            "$palette" "$with_portal"
        if (( skip_services == 0 )); then
            ui_log "Isolated mode: dinit service modifications remain disabled."
        fi
        ;;
    primary|promote)
        checks_run_preflight "$NURI_XDG_CONFIG_HOME" "$NURI_REPO_ROOT"
        if (( skip_packages == 0 )) && ui_is_tty && (( assume_yes == 0 )); then
            if ui_ask_yn "Install core official packages from core-repo.list?" "n"; then
                pkg_install_repo_list "$NURI_REPO_ROOT/installer/packages/core-repo.list" "core-repo.list" "$NURI_ELEVATE_CMD" || true
            fi
            if (( with_cli == 1 )) && ui_ask_yn "Install CLI/TUI packages from cli-tui-repo.list?" "n"; then
                pkg_install_repo_list "$NURI_REPO_ROOT/installer/packages/cli-tui-repo.list" "cli-tui-repo.list" "$NURI_ELEVATE_CMD" || true
            fi
        fi
        deploy_primary "$NURI_REPO_ROOT" "$NURI_XDG_CONFIG_HOME" "$NURI_XDG_CACHE_HOME" "$NURI_XDG_STATE_HOME" \
            "$palette" "$with_cli" "$with_nvim" "$with_lazygit" "$with_portal"
        if (( skip_services == 0 )); then
            services_offer_dinit "$NURI_ELEVATE_CMD"
        fi
        ;;
esac
