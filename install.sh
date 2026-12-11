#!/usr/bin/env bash
# Kit installer: copies (or links) this repo to its install prefix and wires
# the shell into Hyprland and/or eswm — autostart, the essential binds, and
# (Hyprland lua configs) the KIT_SHELL environment. Idempotent: re-running
# only adds what is missing. Your config (~/.config/kit) and shell state
# (~/.local/state/quickshell/kit) are never touched.
#
#   ./install.sh [--compositor=auto|hyprland|eswm|both|none] [--prefix DIR]
#                [--link] [--start] [--dry-run]
#   ./install.sh --uninstall
#
# Default prefix: ${XDG_DATA_HOME:-~/.local/share}/kit
# Compositor auto-detection looks at the config dirs and running processes;
# the lua integrations target the dots-hyprland custom/ layout and the eswm
# Lua config. A classic hyprland.conf gets exec-once + binds appended.
set -euo pipefail

SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PREFIX="${XDG_DATA_HOME:-$HOME/.local/share}/kit"
COMPOSITOR="auto"
MODE="copy"
DRY_RUN=0
START=0
UNINSTALL=0
FORCE=0

usage() {
    sed -n '2,15p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --prefix) PREFIX="${2:?--prefix needs a directory}"; shift 2 ;;
        --prefix=*) PREFIX="${1#--prefix=}"; shift ;;
        --compositor) COMPOSITOR="${2:?--compositor needs a value}"; shift 2 ;;
        --compositor=*) COMPOSITOR="${1#--compositor=}"; shift ;;
        --link) MODE="link"; shift ;;
        --start) START=1; shift ;;
        --dry-run) DRY_RUN=1; shift ;;
        --uninstall) UNINSTALL=1; shift ;;
        --force) FORCE=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) echo "install.sh: unknown argument: $1" >&2; usage >&2; exit 2 ;;
    esac
done

CFGHOME="${XDG_CONFIG_HOME:-$HOME/.config}"
TAG="-- kit-install"          # trailing marker on lines this script adds (lua)
CTAG="# kit-install"          # block marker for hyprland.conf

log()  { printf 'install: %s\n' "$*"; }
warn() { printf 'install: WARNING: %s\n' "$*" >&2; }
die()  { printf 'install: ERROR: %s\n' "$*" >&2; exit 1; }

# run a mutating command, or only print it under --dry-run
run() {
    if [[ $DRY_RUN -eq 1 ]]; then
        printf 'install: [dry-run] %s\n' "$*"
    else
        "$@"
    fi
}

# append LINE to FILE (with TAG comment) unless the exact line is already there
ensure_line() {
    local file="$1" line="$2"
    if [[ ! -f "$file" ]]; then
        if [[ $DRY_RUN -eq 1 ]]; then
            log "[dry-run] would create $file and append: $line"
            return 0
        fi
        mkdir -p "$(dirname "$file")"
        touch "$file"
    fi
    if grep -Fq "$line" "$file"; then
        log "already present in $file: ${line:0:60}..."
        return 0
    fi
    if [[ $DRY_RUN -eq 1 ]]; then
        log "[dry-run] would append to $file: $line"
    else
        printf '%s %s\n' "$line" "$TAG" >> "$file"
        log "added to $file: ${line:0:60}..."
    fi
}

# remove every line carrying the kit-install tag (lua files)
strip_tagged() {
    local file="$1"
    [[ -f "$file" ]] || return 0
    if grep -qF -- "$TAG" "$file"; then
        if [[ $DRY_RUN -eq 1 ]]; then
            log "[dry-run] would remove kit lines from $file"
            return 0
        fi
        local st=0
        grep -vF -- "$TAG" "$file" > "$file.kit-tmp" || st=$?
        if [[ $st -le 1 ]]; then
            mv "$file.kit-tmp" "$file"
            log "removed kit lines from $file"
        else
            rm -f "$file.kit-tmp"
            warn "could not rewrite $file (grep exited $st) — left untouched"
            return 1
        fi
    fi
}

# ---------------------------------------------------------------- dependencies
check_deps() {
    command -v qs >/dev/null 2>&1 \
        || die "quickshell (qs) not found — install it first: sudo pacman -S quickshell"
    local missing=()
    local pair name pkg
    while IFS=: read -r name pkg; do
        command -v "$name" >/dev/null 2>&1 || missing+=("$name ($pkg)")
    done <<'EOF'
grim:grim
slurp:slurp
wl-copy:wl-clipboard
cliphist:cliphist
magick:imagemagick
wtype:wtype
xdg-user-dir:xdg-user-dirs
python3:python
EOF
    if [[ ${#missing[@]} -gt 0 ]]; then
        warn "optional runtime tools missing (shell still installs): ${missing[*]}"
        warn "on Arch: sudo pacman -S grim slurp wl-clipboard cliphist imagemagick wtype xdg-user-dirs python"
    fi
    command -v hyprpicker >/dev/null 2>&1 \
        || warn "hyprpicker missing (only the Settings eyedropper needs it): sudo pacman -S hyprpicker"
    command -v vicinae >/dev/null 2>&1 \
        || warn "vicinae missing (it is the app launcher; the keys will have nothing to open): sudo pacman -S vicinae"
    # the bar's global menu: GTK apps only export their menus when this module
    # is loaded (GTK_MODULES, set in the Hyprland env below); without it the
    # bar just keeps showing window titles. Qt/GMenu apps use their own
    # modules (libdbusmenu-qt, gmenudbusmenuproxy) and need no env.
    if command -v pacman >/dev/null 2>&1 && ! pacman -Qq appmenu-gtk-module >/dev/null 2>&1; then
        warn "appmenu-gtk-module missing (the bar's global menu needs it for GTK apps): sudo pacman -S appmenu-gtk-module"
    fi
    # Qt6 has no libdbusmenu-qt6 package in the repos; the qtilities fork on
    # the AUR is the Qt6 DBusMenu implementation Arch has
    if command -v pacman >/dev/null 2>&1 \
        && ! pacman -Qq libdbusmenu-qtilities6 >/dev/null 2>&1 \
        && ! pacman -Qq libdbusmenu-qtilities6-git >/dev/null 2>&1; then
        warn "libdbusmenu-qtilities6-git missing (Qt6 apps' menus in the bar need it): yay -S libdbusmenu-qtilities6-git (its build also compiles the Qt5 variant, so install qt5-base first)"
    fi
}

# ---------------------------------------------------------------- detection
have_hyprland() {
    [[ -d "$CFGHOME/hypr" ]] || pgrep -x Hyprland >/dev/null 2>&1
}
have_eswm() {
    [[ -f "$CFGHOME/eswm/config.lua" ]] || pgrep -x eswm >/dev/null 2>&1
}

# ---------------------------------------------------------------- install/copy
install_files() {
    if [[ "$PREFIX" == "$SRC" ]]; then
        log "already running from the prefix ($PREFIX) — nothing to copy"
        return 0
    fi
    if [[ -e "$PREFIX" && $MODE == "link" && ! -L "$PREFIX" && $FORCE -eq 0 ]]; then
        die "$PREFIX exists and is not a symlink — remove it or pass --force"
    fi
    if [[ $MODE == "link" ]]; then
        log "linking $PREFIX -> $SRC"
        run mkdir -p "$(dirname "$PREFIX")"
        run ln -sfn "$SRC" "$PREFIX"
        return 0
    fi
    log "copying kit to $PREFIX"
    run mkdir -p "$PREFIX"
    # --exclude=.git keeps the clone's history out of the install; the qmldir
    # files and vendor/ are committed, so no codegen step is needed.
    if [[ $DRY_RUN -eq 0 ]]; then
        tar -C "$SRC" --exclude=.git --exclude=__pycache__ -cf - . | tar -C "$PREFIX" -xf -
    else
        log "[dry-run] would copy the repo tree (minus .git) into $PREFIX"
    fi
}

uninstall_files() {
    if [[ "$PREFIX" == "$SRC" ]]; then
        die "refusing to uninstall: prefix is this repo ($PREFIX). Pass --prefix to the installed copy."
    fi
    if [[ -d "$PREFIX" && -f "$PREFIX/run.sh" && ! -e "$PREFIX/.git" ]]; then
        log "removing $PREFIX"
        run rm -rf "$PREFIX"
    elif [[ -L "$PREFIX" ]]; then
        log "removing symlink $PREFIX"
        run rm -f "$PREFIX"
    else
        log "no installed copy at $PREFIX (skipped)"
    fi
}

# ---------------------------------------------------------------- hyprland (lua layout)
hypr_lua() {
    local custom="$CFGHOME/hypr/custom"
    if [[ $DRY_RUN -eq 0 ]]; then
        mkdir -p "$custom"
        touch "$custom/env.lua" "$custom/execs.lua" "$custom/keybinds.lua"
    fi

    # KIT_SHELL for the session env (port binds expand $KIT_SHELL at dispatch):
    # replace any existing value so a moved install cannot keep the old path.
    local envfile="$custom/env.lua"
    if grep -q 'hl.env("KIT_SHELL"' "$envfile"; then
        if grep -Fqx "hl.env(\"KIT_SHELL\", \"$PREFIX\") $TAG" "$envfile"; then
            log "KIT_SHELL already points at $PREFIX"
        elif [[ $DRY_RUN -eq 1 ]]; then
            log "[dry-run] would set KIT_SHELL=$PREFIX in $envfile"
        else
            grep -v 'hl.env("KIT_SHELL"' "$envfile" > "$envfile.kit-tmp" || true
            printf 'hl.env("KIT_SHELL", "%s") %s\n' "$PREFIX" "$TAG" >> "$envfile.kit-tmp"
            mv "$envfile.kit-tmp" "$envfile"
            log "KIT_SHELL -> $PREFIX in $envfile"
        fi
    else
        ensure_line "$envfile" "hl.env(\"KIT_SHELL\", \"$PREFIX\")"
    fi

    # global menu: GTK apps export their menus to the shell's registrar only
    # when appmenu-gtk-module is loaded into them (check_deps warns without it)
    ensure_line "$envfile" 'hl.env("GTK_MODULES", "appmenu-gtk-module")'

    # autostart, unless a run.sh exec already lives in the execs files
    if grep -qs 'run\.sh' "$custom/execs.lua" "$CFGHOME/hypr/port/hyprland/execs.lua" 2>/dev/null; then
        log "a kit autostart exec already exists — not adding another"
    else
        ensure_line "$custom/execs.lua" "hl.exec_cmd(\"$PREFIX/run.sh -d\")"
    fi

    # Vicinae is the launcher: the shell's palette shortcuts (Super tap, Super+V,
    # Super+Period) all go to it now, so its server has to be up at login. No new
    # binds are added for it here - Hyprland appends binds, and the existing ones
    # dispatch the same shortcut names the shell now answers with Vicinae.
    # --replace: the server binds the display it starts on and stays bound, so a
    # session switch (another compositor on another TTY) must rebind it.
    if grep -qs 'vicinae server' "$custom/execs.lua" "$CFGHOME/hypr/port/hyprland/execs.lua" 2>/dev/null; then
        log "a vicinae autostart exec already exists — not adding another"
    else
        ensure_line "$custom/execs.lua" 'hl.exec_cmd("vicinae server --replace")'
    fi

    ensure_line "$custom/keybinds.lua" \
        "hl.bind(\"SUPER + SHIFT + S\", hl.dsp.exec_cmd(\"$PREFIX/scripts/screenshot-frozen.sh\"), { description = \"Utilities: Screen snip\" })"
    ensure_line "$custom/keybinds.lua" \
        "hl.bind(\"SUPER + I\", hl.dsp.exec_cmd(\"$PREFIX/scripts/settings/open.sh\"), { description = \"Shell: Settings\" })"
}

# ---------------------------------------------------------------- hyprland (classic conf)
hypr_conf() {
    local conf="$CFGHOME/hypr/hyprland.conf"
    [[ -f "$conf" ]] || return 0
    if grep -qF "$CTAG begin" "$conf"; then
        log "hyprland.conf already has a kit block"
        return 0
    fi
    if [[ $DRY_RUN -eq 1 ]]; then
        log "[dry-run] would append a kit block to $conf"
        return 0
    fi
    {
        printf '%s begin (managed by install.sh)\n' "$CTAG"
        printf 'env = GTK_MODULES,appmenu-gtk-module\n'
        printf 'exec-once = %s/run.sh -d\n' "$PREFIX"
        printf 'exec-once = vicinae server --replace\n'
        printf 'bind = SUPER, Space, exec, bash %s/scripts/vicinae-launch.sh toggle\n' "$PREFIX"
        printf 'bind = SUPER, V, exec, bash %s/scripts/vicinae-launch.sh cmd launch clipboard:history\n' "$PREFIX"
        printf 'bind = SUPER, period, exec, bash %s/scripts/vicinae-launch.sh cmd launch core:search-emojis\n' "$PREFIX"
        printf 'bind = SUPER SHIFT, S, exec, %s/scripts/screenshot-frozen.sh\n' "$PREFIX"
        printf 'bind = SUPER, I, exec, %s/scripts/settings/open.sh\n' "$PREFIX"
        printf '%s end\n' "$CTAG"
    } >> "$conf"
    log "appended kit block to $conf"
}

hyprland() {
    if [[ -d "$CFGHOME/hypr/custom" || -f "$CFGHOME/hypr/hyprland.lua" ]]; then
        hypr_lua
    fi
    hypr_conf
}

# ---------------------------------------------------------------- eswm
eswm() {
    local conf="$CFGHOME/eswm/config.lua"
    if [[ ! -f "$conf" ]]; then
        warn "no eswm config at $conf — creating one with only the kit block; add your own binds around it"
        run mkdir -p "$(dirname "$conf")"
        [[ $DRY_RUN -eq 1 ]] || printf -- '-- eswm config (created by kit install.sh)\n' > "$conf"
    fi
    # autostart: add only when no kit run.sh exec is already present (a second
    # instance would fight the running shell for the lock/portal roles)
    if grep -q 'kit/run\.sh\|/run\.sh' "$conf" 2>/dev/null; then
        log "an autostart exec already exists in $conf — not adding another"
    else
        ensure_line "$conf" "es.dsp.exec_cmd(\"$PREFIX/run.sh\")"
    fi
    ensure_line "$conf" "es.bind_cmd(\"Ctrl+Alt+w\", \"qs -p $PREFIX/shell.qml ipc call wallpaperSelector toggle\")"
    ensure_line "$conf" "es.bind_cmd(\"Super+Shift+s\", \"$PREFIX/scripts/screenshot-frozen.sh\")"
    ensure_line "$conf" "es.bind_cmd(\"Super+i\", \"$PREFIX/scripts/settings/open.sh\")"
    # Vicinae is the launcher here too, bound directly so it answers even when the
    # shell does not. Its server autostarts with the session, like the kit shell.
    # --replace: the server binds the display it starts on and stays bound, so a
    # session switch (another compositor on another TTY) must rebind it.
    ensure_line "$conf" 'es.dsp.exec_cmd("vicinae server --replace")'
    # An older kit install bound Super+Space to the shell's own palette over IPC;
    # drop that tagged line rather than bind the key twice (an untagged line of
    # the person's own is theirs to move).
    if [[ $DRY_RUN -eq 0 ]] && grep -Fq 'ipc call search open' "$conf"; then
        awk -v pat='ipc call search open' -v tag="$TAG" \
            'index($0, pat) && index($0, tag) { next } { print }' \
            "$conf" > "$conf.kit-tmp" && mv "$conf.kit-tmp" "$conf"
        log "removed the old kit Super+Space palette bind from $conf"
    fi
    # through vicinae-launch.sh, not vicinae directly: it rebinds the server to
    # this display when it was started under the other compositor
    ensure_line "$conf" "es.bind_cmd(\"Super+Space\", \"bash $PREFIX/scripts/vicinae-launch.sh toggle\")"
    ensure_line "$conf" "es.bind_cmd(\"Super+Alt+Return\", \"bash $PREFIX/scripts/vicinae-launch.sh cmd launch clipboard:history\")"
    ensure_line "$conf" "es.bind_cmd(\"Super+Period\", \"bash $PREFIX/scripts/vicinae-launch.sh cmd launch core:search-emojis\")"
    ensure_line "$conf" "es.bind_cmd(\"Super+v\", \"bash $PREFIX/scripts/vicinae-launch.sh cmd launch clipboard:history\")"
}

uninstall_compositors() {
    strip_tagged "$CFGHOME/hypr/custom/env.lua"
    strip_tagged "$CFGHOME/hypr/custom/execs.lua"
    strip_tagged "$CFGHOME/hypr/custom/keybinds.lua"
    strip_tagged "$CFGHOME/eswm/config.lua"
    local conf="$CFGHOME/hypr/hyprland.conf"
    if [[ -f "$conf" ]] && grep -qF "$CTAG begin" "$conf"; then
        if [[ $DRY_RUN -eq 1 ]]; then
            log "[dry-run] would remove kit block from $conf"
            return 0
        fi
        awk -v tag="$CTAG" '$0 ~ tag" begin" {skip=1} !skip {print} $0 ~ tag" end" {skip=0}' \
            "$conf" > "$conf.kit-tmp" && mv "$conf.kit-tmp" "$conf"
        log "removed kit block from $conf"
    fi
    log "user config (~/.config/kit) and state were left alone"
}

# ---------------------------------------------------------------- main
check_deps

if [[ $UNINSTALL -eq 1 ]]; then
    uninstall_files
    uninstall_compositors
    log "done (config/state kept; remove ~/.config/kit by hand if unwanted)"
    exit 0
fi

install_files

want_hypr=0; want_eswm=0
case "$COMPOSITOR" in
    auto)
        have_hyprland && want_hypr=1
        have_eswm && want_eswm=1
        if [[ $want_hypr -eq 0 && $want_eswm -eq 0 ]]; then
            warn "no Hyprland or eswm config detected — files installed to $PREFIX only"
            warn "re-run with --compositor=hyprland or --compositor=eswm once a config exists"
        fi
        ;;
    hyprland) want_hypr=1 ;;
    eswm) want_eswm=1 ;;
    both) want_hypr=1; want_eswm=1 ;;
    none) ;;
    *) die "unknown --compositor value: $COMPOSITOR (want auto|hyprland|eswm|both|none)" ;;
esac

[[ $want_hypr -eq 1 ]] && hyprland
[[ $want_eswm -eq 1 ]] && eswm

if [[ $START -eq 1 && $DRY_RUN -eq 0 ]]; then
    log "starting kit from $PREFIX"
    "$PREFIX/run.sh" -d
fi

hyp_word="skipped"; esw_word="skipped"
[[ $want_hypr -eq 1 ]] && hyp_word="configured"
[[ $want_eswm -eq 1 ]] && esw_word="configured"
cat <<EOF

Kit installed to $PREFIX

Compositors: Hyprland $hyp_word, eswm $esw_word
Picker: Ctrl+Super+T (Hyprland) / Ctrl+Alt+W (eswm) opens Kit's wallpaper selector
Launcher: Vicinae - Hyprland Super tap / Super+V (clipboard) / Super+. (emoji);
          eswm Super+Space / Super+Alt+Return / Super+.

Start / restart it with:  $PREFIX/run.sh -d
Stop it with:             qs kill -p $PREFIX/shell.qml
First run creates ~/.config/kit/config.json with defaults.

Hyprland picks config changes up via:  hyprctl reload
eswm reads its config at startup: restart the session (or your build's reload).
EOF
