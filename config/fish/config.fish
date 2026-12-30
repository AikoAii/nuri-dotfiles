# Nuri — Lightweight Fish shell configuration
# No heavy plugins, no hardcoded user paths or cargo assumptions.

if test -d "$HOME/.local/bin"
    fish_add_path -g "$HOME/.local/bin"
end

if test -d "$HOME/.cargo/bin"
    fish_add_path -g "$HOME/.cargo/bin"
end

if command -q nvim
    set -gx EDITOR nvim
else if command -q vim
    set -gx EDITOR vim
else
    set -gx EDITOR nano
end
set -gx VISUAL $EDITOR

if command -q bat
    set -gx MANPAGER "sh -c 'col -bx | bat -l man -p'"
end

if command -q fd
    set -gx FZF_DEFAULT_COMMAND "fd --type f --hidden --follow --exclude .git"
end

if status is-interactive
    set -g fish_greeting

    if command -q starship
        starship init fish | source
    end

    if command -q zoxide
        zoxide init fish | source
    end

    if command -q fzf
        fzf --fish 2>/dev/null | source
    end

    if command -q yazi
        function yy --description "Yazi wrapper that changes cwd on exit"
            set -l tmp (mktemp -t "yazi-cwd.XXXXXX")
            yazi $argv --cwd-file="$tmp"
            if set -l cwd (command cat -- "$tmp"); and test -n "$cwd"; and test "$cwd" != "$PWD"
                builtin cd -- "$cwd"
            end
            command rm -f -- "$tmp"
        end
    end
end
