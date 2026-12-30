# shellcheck shell=bash
# Nuri installer UI primitives (pure Bash, source-only, no side effects).

if [[ -n "${_NURI_UI_LOADED:-}" ]]; then
    return 0
fi
_NURI_UI_LOADED=1

NURI_NO_COLOR="${NO_COLOR:-0}"

ui_colors_enabled() {
    [[ -t 1 && "${NURI_NO_COLOR:-0}" != "1" ]]
}

ui_log() {
    if ui_colors_enabled; then
        printf '\033[1;34m[INFO]\033[0m %s\n' "$*"
    else
        printf '[INFO] %s\n' "$*"
    fi
}

ui_ok() {
    if ui_colors_enabled; then
        printf '\033[1;32m[OK]\033[0m   %s\n' "$*"
    else
        printf '[OK]   %s\n' "$*"
    fi
}

ui_warn() {
    if ui_colors_enabled; then
        printf '\033[1;33m[WARN]\033[0m %s\n' "$*" >&2
    else
        printf '[WARN] %s\n' "$*" >&2
    fi
}

ui_err() {
    if ui_colors_enabled; then
        printf '\033[1;31m[ERR]\033[0m  %s\n' "$*" >&2
    else
        printf '[ERR]  %s\n' "$*" >&2
    fi
}

ui_banner() {
    local step="$1" title="$2"
    printf '\n'
    if ui_colors_enabled; then
        printf '\033[1;36m=== [%s] %s ===\033[0m\n' "$step" "$title"
    else
        printf '=== [%s] %s ===\n' "$step" "$title"
    fi
}

ui_is_tty() {
    [[ -t 0 && -t 1 ]]
}

# Prompt y/n until valid answer. Usage: ui_ask_yn "Question?" "n"
ui_ask_yn() {
    local prompt="$1" default="${2:-n}" hint ans
    if [[ "$default" == "y" ]]; then
        hint="[Y/n]"
    else
        hint="[y/N]"
    fi

    while true; do
        printf '%s %s: ' "$prompt" "$hint"
        IFS= read -r ans || return 1
        ans="${ans,,}"
        [[ -z "$ans" ]] && ans="$default"
        case "$ans" in
            y|yes) return 0 ;;
            n|no)  return 1 ;;
            *)     ui_warn "Please enter y or n." ;;
        esac
    done
}

# Single numbered menu selection. Result stored in UI_CHOICE (1-based index).
ui_menu_select() {
    local prompt="$1" default_idx="$2"
    shift 2
    local -a opts=("$@")
    local i ans
    UI_CHOICE=""

    for i in "${!opts[@]}"; do
        printf '  [%d] %s\n' "$((i + 1))" "${opts[$i]}"
    done

    while true; do
        printf '%s [default %d]: ' "$prompt" "$default_idx"
        IFS= read -r ans || return 1
        [[ -z "$ans" ]] && ans="$default_idx"
        if [[ "$ans" =~ ^[0-9]+$ ]] && (( ans >= 1 && ans <= ${#opts[@]} )); then
            # shellcheck disable=SC2034
            UI_CHOICE="$ans"
            return 0
        fi
        ui_warn "Enter a number between 1 and ${#opts[@]}."
    done
}

# Multi-toggle checklist.
# Accepts nameref to label array and nameref to 0/1 state array.
ui_menu_multi_toggle() {
    local -n _labels="$1"
    local -n _states="$2"
    local title="${3:-Select options}"
    local i line tok

    while true; do
        printf '\n%s\n' "$title"
        for i in "${!_labels[@]}"; do
            local mark=" "
            [[ "${_states[$i]}" == "1" ]] && mark="x"
            printf '  [%d] [%s] %s\n' "$((i + 1))" "$mark" "${_labels[$i]}"
        done
        printf 'Toggle numbers (e.g. "1 3"), [a]ll, [n]one, [Enter] continue: '
        IFS= read -r line || return 1
        [[ -z "$line" ]] && return 0

        case "${line,,}" in
            a)
                for i in "${!_states[@]}"; do _states[i]=1; done
                ;;
            n)
                for i in "${!_states[@]}"; do _states[i]=0; done
                ;;
            *)
                for tok in $line; do
                    if [[ "$tok" =~ ^[0-9]+$ ]] && (( tok >= 1 && tok <= ${#_labels[@]} )); then
                        local idx=$((tok - 1))
                        if [[ "${_states[$idx]}" == "1" ]]; then
                            _states[idx]=0
                        else
                            _states[idx]=1
                        fi
                    else
                        ui_warn "Ignoring invalid selection: $tok"
                    fi
                done
                ;;
        esac
    done
}

# Print or run a command respecting NURI_DRY_RUN.
ui_run_cmd() {
    if [[ "${NURI_DRY_RUN:-0}" == "1" ]]; then
        printf '[DRY-RUN] %s\n' "$(nuri_print_cmd "$@")"
        return 0
    fi
    "$@"
}
