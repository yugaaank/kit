#!/usr/bin/env bash
# Kit installer: installs every dependency, copies (or links) this repo to
# its install prefix, and wires the shell into eswm — a complete eswm
# config on a new system, or just the missing kit lines on an existing
# one. Hyprland config is never touched. Idempotent: re-running only adds
# what is missing. Your kit config (~/.config/kit) and shell state
# (~/.local/state/quickshell/kit) are kept. An existing palette is applied
# to Nordend, GTK and KDE according to Kit's wallpaper settings.
#
#   ./install.sh [--compositor=eswm|none] [--prefix DIR] [--link]
#                [--no-deps] [--start] [--dry-run]
#   ./install.sh --uninstall
#
# Default prefix: ${XDG_CONFIG_HOME:-~/.config}/kit
# --start also execs eswm itself when run from a local TTY with no session
# running (kit then autostarts from the eswm config). Inside a graphical
# session the shell is started detached instead.
set -euo pipefail

SRC="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PREFIX="${XDG_CONFIG_HOME:-$HOME/.config}/kit"
COMPOSITOR="eswm"
MODE="copy"
DRY_RUN=0
START=0
UNINSTALL=0
FORCE=0
NO_DEPS=0

usage() {
    cat <<'EOF'
Kit installer: installs dependencies, installs this repo to its prefix,
and wires the shell into eswm (complete config if none exists, missing
kit lines otherwise). Hyprland config is never touched.

  ./install.sh [--compositor=eswm|none] [--prefix DIR] [--link]
               [--no-deps] [--start] [--dry-run]
  ./install.sh --uninstall

Default prefix: ${XDG_CONFIG_HOME:-~/.config}/kit
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --prefix) PREFIX="${2:?--prefix needs a directory}"; shift 2 ;;
        --prefix=*) PREFIX="${1#--prefix=}"; shift ;;
        --compositor) COMPOSITOR="${2:?--compositor needs a value}"; shift 2 ;;
        --compositor=*) COMPOSITOR="${1#--compositor=}"; shift ;;
        --link) MODE="link"; shift ;;
        --no-deps) NO_DEPS=1; shift ;;
        --start) START=1; shift ;;
        --dry-run) DRY_RUN=1; shift ;;
        --uninstall) UNINSTALL=1; shift ;;
        --force) FORCE=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) echo "install.sh: unknown argument: $1" >&2; usage >&2; exit 2 ;;
    esac
done
case "$COMPOSITOR" in
    auto) COMPOSITOR="eswm" ;;
    eswm|none) ;;
    hyprland|both)
        echo "install.sh: --compositor=$COMPOSITOR is not supported: this installer only writes eswm config and never touches Hyprland config" >&2
        exit 2 ;;
    *) echo "install.sh: unknown --compositor value: $COMPOSITOR (want eswm|none)" >&2; exit 2 ;;
esac

# ESwm and Quickshell compare shell paths textually, so keep the install
# prefix canonical even when the caller reached the repo through a symlink.
PREFIX="$(realpath -m -- "$PREFIX")"

CFGHOME="${XDG_CONFIG_HOME:-$HOME/.config}"
TAG="-- kit-install"          # trailing marker on lines this script adds (lua)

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

# add a bind line unless the key is already bound in the file (the person's
# own bind wins, whatever its action)
ensure_bind() {
    local file="$1" key="$2" line="$3"
    if [[ -f "$file" ]] && grep -qF "\"$key\"" "$file"; then
        log "bind $key already present in $file — left alone"
        return 0
    fi
    ensure_line "$file" "$line"
}

# Move Kit's previous notification/control-panel shortcut pair while leaving
# unrelated user bindings untouched.
upgrade_drawer_binds() {
    local file="$1"
    [[ -f "$file" ]] || return 0
    if [[ $DRY_RUN -eq 1 ]]; then
        log "[dry-run] would update Kit notification and control-panel binds in $file"
        return 0
    fi
    awk '
        /es\.bind_cmd\("Super\+n",/ && /sidebarRight/ {
            print "es.bind_cmd(\"Super+n\", \"qs -p " shell " ipc call notifications toggle\")"
            print "es.bind_cmd(\"Super+a\", \"qs -p " shell " ipc call sidebarRight toggle\")"
            next
        }
        { print }
    ' shell="$PREFIX/shell.qml" "$file" > "$file.kit-tmp" && mv "$file.kit-tmp" "$file"
    if ! grep -qF 'es.bind_cmd("Super+n", "qs -p '"$PREFIX"'/shell.qml ipc call notifications toggle")' "$file"; then
        ensure_bind "$file" "Super+n" "es.bind_cmd(\"Super+n\", \"qs -p $PREFIX/shell.qml ipc call notifications toggle\")"
    fi
    ensure_bind "$file" "Super+a" "es.bind_cmd(\"Super+a\", \"qs -p $PREFIX/shell.qml ipc call sidebarRight toggle\")"
}

# Update the previous Kit-owned window animation tuple without touching
# unrelated eswm animation settings.
upgrade_window_animation() {
    local file="$1"
    [[ -f "$file" ]] || return 0
    if ! grep -qE "open_ms = (480|420|600)" "$file" || \
        ! grep -qE "close_ms = (360|300|450)" "$file"; then
        return 0
    fi
    if [[ $DRY_RUN -eq 1 ]]; then
        log "[dry-run] would update Kit window animation values in $file"
        return 0
    fi
    awk '
        /animation[[:space:]]*=[[:space:]]*{/ { in_animation = 1 }
        in_animation {
            sub(/open_ms = (480|420|600)/, "open_ms = 240")
            sub(/close_ms = (360|300|450)/, "close_ms = 180")
            sub(/popin_open = (0.96|0.92|0.90)/, "popin_open = 0.96")
            sub(/popin_close = (0.96|0.92|0.90)/, "popin_close = 0.96")
        }
        in_animation && /^[[:space:]]*},?[[:space:]]*$/ { in_animation = 0 }
        { print }
    ' "$file" > "$file.kit-tmp" && mv "$file.kit-tmp" "$file"
    log "updated Kit window animation values in $file"
}

# Add the compositor defaults and shortcuts introduced with the current Kit
# eSWM integration. Existing user bindings win; these only fill absent keys.
upgrade_eswm_defaults() {
    local file="$1"
    [[ -f "$file" ]] || return 0

    # Older Kit templates used cycle_focus for the horizontal arrows. Replace
    # only those exact generated lines; unrelated user bindings remain intact.
    if [[ $DRY_RUN -eq 1 ]]; then
        if grep -qF 'es.bind("Super+Left", "cycle_focus_prev")' "$file" ||
            grep -qF 'es.bind("Super+Right", "cycle_focus_next")' "$file"; then
            log "[dry-run] would update Kit directional focus binds in $file"
        fi
    else
        sed \
            -e 's/es\.bind("Super+Left", "cycle_focus_prev")/es.bind("Super+Left", "focus_left")/' \
            -e 's/es\.bind("Super+Right", "cycle_focus_next")/es.bind("Super+Right", "focus_right")/' \
            "$file" > "$file.kit-tmp" && mv "$file.kit-tmp" "$file"
    fi

    ensure_bind "$file" "Super+equal" 'es.bind("Super+equal", "zoom_in")'
    ensure_bind "$file" "Super+Shift+equal" 'es.bind("Super+Shift+equal", "zoom_in")'
    ensure_bind "$file" "Super+plus" 'es.bind("Super+plus", "zoom_in")'
    ensure_bind "$file" "Super+minus" 'es.bind("Super+minus", "zoom_out")'
    ensure_bind "$file" "Super+KP_Add" 'es.bind("Super+KP_Add", "zoom_in")'
    ensure_bind "$file" "Super+KP_Subtract" 'es.bind("Super+KP_Subtract", "zoom_out")'
    ensure_bind "$file" "Super+Up" 'es.bind("Super+Up", "focus_up")'
    ensure_bind "$file" "Super+Down" 'es.bind("Super+Down", "focus_down")'
    ensure_bind "$file" "Super+Alt+m" 'es.bind_cmd("Super+Alt+m", "spotify")'
    ensure_bind "$file" "Super+w" 'es.bind_cmd("Super+w", "helium-browser")'

    if ! grep -qF 'set_titlebar_palette_path(' "$file"; then
        ensure_line "$file" 'es.dsp.set_titlebar_palette_path((os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")) .. "/quickshell/kit/user/generated/colors.json")'
    fi
    if ! grep -qF 'set_maximize_mode("edge")' "$file"; then
        ensure_line "$file" 'es.dsp.set_maximize_mode("edge")'
    fi
    if ! grep -qF 'set_tiling_layout("dwindle")' "$file"; then
        ensure_line "$file" 'es.dsp.set_tiling_layout("dwindle")'
    fi
}

# Update the screenshot bind written by older installers. The script opens
# slurp's area selector, then captures the selection with grim.
upgrade_screenshot_bind() {
    local file="$1" old="$2" new="$3"
    grep -Fq "$old" "$file" || return 0
    if [[ $DRY_RUN -eq 1 ]]; then
        log "[dry-run] would update the screenshot bind in $file"
        return 0
    fi
    awk -v old="$old" -v new="$new" '
        { pos = index($0, old); if (pos) print substr($0, 1, pos - 1) new substr($0, pos + length(old)); else print }
    ' "$file" > "$file.kit-tmp" && mv "$file.kit-tmp" "$file"
    log "updated the screenshot bind in $file"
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
# Every binary the shell execs (DEVELOPING.md "Binaries"), as Arch packages.
# kit draws its own wallpaper, so no wallpaper daemon (awww/swww) is needed;
# the wallpaper-related tools here are the palette ones (magick, matugen).
DEP_PKGS=(
    quickshell grim slurp wl-clipboard cliphist imagemagick wtype
    xdg-user-dirs python python-gobject jq fd ripgrep playerctl cava ffmpeg
    brightnessctl matugen libqalculate tesseract wf-recorder hyprpicker
    upower networkmanager libsecret gnome-keyring glib2 udisks2 libnotify
    xdg-utils gtk3 hyprsunset pacman-contrib ydotool fprintd ddcutil
    xdg-desktop-portal xdg-desktop-portal-gtk xdg-desktop-portal-wlr zenity
    ttf-jetbrains-mono-nerd adw-gtk-theme gsettings-desktop-schemas kconfig
)
# command:package pairs for the still-missing report after an install attempt
DEP_CMDS=(
    "qs:quickshell" "grim:grim" "slurp:slurp" "wl-copy:wl-clipboard"
    "cliphist:cliphist" "magick:imagemagick" "wtype:wtype"
    "xdg-user-dir:xdg-user-dirs" "python3:python" "jq:jq" "fd:fd" "rg:ripgrep"
    "playerctl:playerctl" "cava:cava" "ffmpeg:ffmpeg"
    "brightnessctl:brightnessctl" "matugen:matugen" "qalc:libqalculate"
    "tesseract:tesseract" "wf-recorder:wf-recorder" "hyprpicker:hyprpicker"
    "wpctl:wireplumber" "nmcli:networkmanager" "secret-tool:libsecret"
    "gio:glib2" "udisksctl:udisks2" "notify-send:libnotify"
    "xdg-open:xdg-utils" "gtk-launch:gtk3" "hyprsunset:hyprsunset"
    "gsettings:glib2" "kwriteconfig6:kconfig"
    "checkupdates:pacman-contrib" "ydotool:ydotool" "ddcutil:ddcutil"
    "zenity:zenity"
)

report_missing() {
    local missing=() pair name pkg
    for pair in "${DEP_CMDS[@]}"; do
        name="${pair%%:*}"; pkg="${pair##*:}"
        command -v "$name" >/dev/null 2>&1 || missing+=("$name ($pkg)")
    done
    python3 -c "from gi.repository import Gio" 2>/dev/null || missing+=("gi (python-gobject)")
    # Portal backends live in /usr/lib, invisible to command -v: probe directly.
    local bin
    for bin in xdg-desktop-portal xdg-desktop-portal-gtk xdg-desktop-portal-wlr; do
        [[ -x "/usr/lib/$bin" ]] || missing+=("$bin ($bin)")
    done
    if [[ ${#missing[@]} -gt 0 ]]; then
        warn "still missing (affected features degrade on their own): ${missing[*]}"
    fi
}

# Build the tested release without changing desktop portal or MIME preferences.
install_nordend() (
    command -v nordend >/dev/null && return 0
    if [[ $NO_DEPS -eq 1 ]]; then
        warn "Super+E requires nordend (--no-deps skips installation)"
        return 0
    fi
    log "installing Nordend v0.19.1 to /usr/local"
    if [[ $DRY_RUN -eq 1 ]]; then
        log "[dry-run] would build and install Nordend"
        return 0
    fi
    local work sudo_cmd=()
    [[ $EUID -eq 0 ]] || sudo_cmd=(sudo)
    work=$(mktemp -d)
    trap 'rm -rf "$work"' EXIT
    git clone --depth 1 --branch v0.19.1 https://github.com/0rgl/nordend.git "$work/src"
    [[ $(git -C "$work/src" rev-parse HEAD) == f5234e0cc08f2744c6217aef5101af6784488a9d ]] ||
        die "unexpected Nordend release revision"
    cmake -S "$work/src" -B "$work/build" -G Ninja -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX=/usr/local -DNORDEND_BUILD_TESTS=OFF -DNORDEND_WERROR=OFF
    cmake --build "$work/build"
    "${sudo_cmd[@]}" cmake --install "$work/build" --strip
)

upgrade_file_manager() {
    local file="$1"
    # Match only the previous Kit default, including installer-tagged lines.
    local old='^[[:space:]]*es\.bind_cmd\("Super\+e",[[:space:]]*"nautilus"\)[[:space:]]*(-- kit-install)?$'
    if grep -Eq "$old" "$file"; then
        run sed -Ei "/$old/"'s/"nautilus"/"nordend"/' "$file"
        return 0
    fi
    if grep -Fq "'Super+e'" "$file"; then return 0; fi
    ensure_bind "$file" "Super+e" 'es.bind_cmd("Super+e", "nordend")'
}

install_deps() {
    if [[ $NO_DEPS -eq 1 ]]; then
        log "--no-deps: skipping dependency installation"
        report_missing
        return 0
    fi
    if ! command -v nordend >/dev/null; then
        DEP_PKGS+=(gcc cmake ninja pkgconf git gettext wayland wayland-protocols libglvnd
            libxkbcommon harfbuzz freetype2 fontconfig tomlplusplus libwebp libjxl pcre2 zlib)
    fi
    log "installing dependencies (${DEP_PKGS[*]})"
    if command -v pacman >/dev/null 2>&1; then
        local sudo_cmd=()
        [[ $(id -u) -ne 0 ]] && sudo_cmd=(sudo)
        if ! run "${sudo_cmd[@]}" pacman -Sy --needed --noconfirm "${DEP_PKGS[@]}"; then
            # One package failing to download (a mirror 404ing a version the
            # local database already moved past) aborts the whole bulk
            # transaction — quickshell included. Retry one by one so a
            # single failure only costs that one package.
            warn "bulk install failed — retrying packages one by one"
            local failed=()
            local pkg
            for pkg in "${DEP_PKGS[@]}"; do
                run "${sudo_cmd[@]}" pacman -S --needed --noconfirm "$pkg" || failed+=("$pkg")
            done
            [[ ${#failed[@]} -gt 0 ]] && warn "could not install: ${failed[*]} (features using them degrade on their own)"
        fi
    else
        warn "pacman not found (non-Arch?): install these packages with your distro's tool: ${DEP_PKGS[*]}"
    fi
    # No launcher program to install: the Super launcher is built into the
    # shell (Super+Space / Super+V / Super+Period go over its `search` IPC).
    report_missing
}

# kit's bundled fonts (Tacit Sans family + Material Symbols). The Nerd Font
# package above covers the mono glyphs. A missing font is silent (Qt
# substitutes), so install them rather than warn about them.
install_fonts() {
    local dest="${XDG_DATA_HOME:-$HOME/.local/share}/fonts/tacit-kit"
    local font
    for font in "$SRC"/assets/fonts/*.ttf; do
        [[ -e "$font" ]] || continue
        run install -Dm644 "$font" "$dest/$(basename "$font")"
    done
    if [[ -d "$dest" ]]; then
        run fc-cache -f >/dev/null 2>&1 || warn "fc-cache failed (fonts appear after the next fc-cache)"
        log "kit fonts installed to $dest"
    fi
}

# Python venv for the palette-from-wallpaper helpers. The scripts import
# materialyoucolor + pillow only; without the venv the palette falls back
# to literals. PATH in the session must reach it as kit expects:
# ${XDG_STATE_HOME:-~/.local/state}/quickshell/.venv
install_venv() {
    local venv="${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/.venv"
    if [[ ! -x "$venv/bin/python3" ]]; then
        log "creating kit Python venv at $venv"
        run python3 -m venv "$venv" \
            || warn "venv creation failed — palette generation will fall back to plain colours"
    fi
    if [[ -x "$venv/bin/pip" ]]; then
        run "$venv/bin/pip" install --quiet materialyoucolor pillow \
            || warn "pip install failed — palette generation will fall back to plain colours"
    fi
}

install_app_themes() {
    local palette="${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/kit/user/generated/colors.json"
    if [[ ! -s "$palette" ]]; then
        log "Nordend, GTK and KDE themes will be generated with the first wallpaper palette"
        return 0
    fi
    if ! jq -e 'type == "object" and (.primary and .background and .onSurface)' "$palette" >/dev/null; then
        warn "cannot validate Kit palette; leaving app themes unchanged"
        return 0
    fi
    log "applying Kit wallpaper theme settings for Nordend, GTK and KDE"
    run bash "$PREFIX/scripts/colors/export_app_themes.sh" "$palette" \
        || warn "app theme export failed; check Nordend, GTK and KDE configuration"
}

# Screen sharing on eswm goes through xdg-desktop-portal-wlr, which needs a
# chooser config naming a chooser script: eswm's staged
# /usr/lib/eswm/portal-chooser.sh when present, else kit's bundled copy.
# Wire the user config (both the generic and desktop-named files portal-wlr
# reads) without clobbering a chooser the person already chose. A stale
# ~/.config/xdg-desktop-portal/eswm-portals.conf outranks the system routing
# and can silently drop ScreenCast — warn about that shape (always, not only
# when a chooser exists) instead of deleting a user's file.
install_portal_wlr_config() {
    local shadow="${XDG_CONFIG_HOME:-$HOME/.config}/xdg-desktop-portal/eswm-portals.conf"
    if [[ -f "$shadow" ]] && ! grep -qE 'ScreenCast=wlr' "$shadow"; then
        warn "$shadow does not route ScreenCast to wlr and shadows the system eswm portal routing — screen sharing will find no sources until it is fixed or removed"
    fi
    local chooser="/usr/lib/eswm/portal-chooser.sh"
    [[ -x "$chooser" ]] || chooser="$PREFIX/scripts/portal-wlr-chooser.sh"
    if [[ ! -x "$chooser" && ! -x "$SRC/scripts/portal-wlr-chooser.sh" ]]; then
        warn "no portal chooser found ($chooser missing) — skipping portal-wlr chooser config; screen sharing will have no source picker"
        return 0
    fi
    local dir="${XDG_CONFIG_HOME:-$HOME/.config}/xdg-desktop-portal-wlr"
    local conf target
    for conf in config eswm; do
        target="$dir/$conf"
        # A chooser_cmd already naming something else is the person's choice.
        if [[ -f "$target" ]] && grep -qE '^[[:space:]]*chooser_cmd=' "$target" \
            && ! grep -qF "chooser_cmd=$chooser" "$target"; then
            log "portal-wlr config $target already names a chooser — left alone"
            continue
        fi
        if [[ $DRY_RUN -eq 1 ]]; then
            log "[dry-run] would write $target (chooser $chooser)"
        else
            run mkdir -p "$dir"
            printf '[screencast]\nchooser_type=simple\nchooser_cmd=%s\n' "$chooser" > "$target"
            log "portal-wlr chooser config: $target"
        fi
    done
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
    log "refreshing kit at $PREFIX"
    run mkdir -p "$PREFIX"
    # The prefix is Kit's managed application tree. Remove old shipped files
    # before extracting the new tree so deleted widgets and stale qmldirs do
    # not survive an update. Keep only the user's Kit settings and their
    # adjacent backups; runtime state lives under XDG_STATE_HOME.
    if [[ $DRY_RUN -eq 0 ]]; then
        find "$PREFIX" -mindepth 1 -maxdepth 1 \
            ! -name 'config.json' \
            ! -name 'config.json.bak*' \
            -exec rm -rf -- {} +
        # --exclude=.git keeps the clone's history out of the install; the
        # qmldir files and vendor/ are committed, so no codegen step is needed.
        tar -C "$SRC" --exclude=.git --exclude=__pycache__ --exclude='./config.json*' \
            --exclude='./workspace-*.png' -cf - . | tar -C "$PREFIX" -xf -
    else
        log "[dry-run] would replace shipped files while keeping $PREFIX/config.json*"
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

# ---------------------------------------------------------------- eswm
# A new system gets the complete config (every bind kit needs, kit
# autostart, decorations with eswm's own dock off). An existing config
# keeps the person's binds and only gains the missing kit lines.
rewrite_kit_paths() {
    local file="$1" line old_prefix old_prefix_sed prefix_path_sed
    [[ -f "$file" ]] || return 0

    # Prefer the literal autostart path. Older configs may instead keep the
    # install root in `kit_dir` or `shell`; both must follow the new prefix or
    # the next eswm login will resurrect the old shell.
    line="$(grep -m1 -E 'es\.dsp\.exec_cmd\("[^"]+/run\.sh"' "$file" || true)"
    if [[ -n "$line" ]]; then
        old_prefix="${line#*es.dsp.exec_cmd(\"}"
        old_prefix="${old_prefix%/run.sh\"*}"
    else
        line="$(grep -m1 -E '^local (kit_dir|shell) = "[^"]+"' "$file" || true)"
        old_prefix="${line#*= \"}"
        old_prefix="${old_prefix%\"*}"
    fi
    [[ -n "$old_prefix" && "$old_prefix" != "$PREFIX" ]] || return 0

    old_prefix_sed="$(printf '%s' "$old_prefix" | sed 's/[\\&|]/\\\\&/g')"
    prefix_path_sed="$(printf '%s' "$PREFIX" | sed 's/[\\&|]/\\\\&/g')"
    if [[ $DRY_RUN -eq 1 ]]; then
        log "[dry-run] would replace Kit path $old_prefix with $PREFIX in $file"
    else
        sed "s|$old_prefix_sed|$prefix_path_sed|g" "$file" > "$file.kit-tmp" && mv "$file.kit-tmp" "$file"
        log "updated Kit path in $file: $old_prefix -> $PREFIX"
    fi
}

# Route the default keys through Kit so the meter and slider follow each step.
install_eswm_brightness() {
    local conf="$1" key action step old binding
    for key in XF86MonBrightnessUp XF86MonBrightnessDown; do
        if [[ "$key" == XF86MonBrightnessUp ]]; then
            action=increment step=+5%
        else
            action=decrement step=5%-
        fi
        old="es.bind_cmd(\"$key\", \"brightnessctl set $step\")"
        binding="es.bind_cmd(\"$key\", \"qs -p '$PREFIX/shell.qml' ipc call brightness $action || brightnessctl --class backlight set $step\")"
        if grep -Fxq "$old" "$conf"; then
            if [[ $DRY_RUN -eq 0 ]]; then
                awk -v old="$old" -v new="$binding" '{print ($0 == old ? new : $0)}' "$conf" > "$conf.kit-tmp" && mv "$conf.kit-tmp" "$conf"
            fi
        elif ! grep -Eq "['\"]$key['\"]" "$conf"; then
            ensure_bind "$conf" "$key" "$binding"
        fi
    done
}

# Keep custom decoration rules in charge. Older eswm builds skip this block.
install_eswm_titlebar() {
    local conf="$1" file
    file="$(dirname "$conf")/kit-titlebar.lua"
    if grep -Eq '^[[:space:]]*(es[.]titlebar|es[.]dsp[.]set_titlebar_height|titlebar_height[[:space:]]*=)|kit-titlebar[.]lua' "$conf"; then
        return 0
    fi
    if [[ $DRY_RUN -eq 1 ]]; then
        log "[dry-run] would install minimal titlebar settings in $file"
        return 0
    fi
    if [[ ! -e "$file" ]]; then
        cat > "$file" <<'EOF'
-- Kit Settings updates only the local values below.
local enabled = true
local glass = false
local height = 28
local icon_size = 16
local title = true
local floating = true
local tiled = false
local maximized = false

return {
    enabled = enabled, glass = glass, height = height,
    icon_size = icon_size, title = title,
    floating = floating, tiled = tiled, maximized = maximized,
    buttons = { order = { "minimize", "maximize", "close" }, size = 24, spacing = 3, radius = 6, icon_size = 12 },
    apps = {
        -- Force a server titlebar when a terminal skips decoration negotiation.
        kitty = { enabled = true },
        vesktop = { enabled = false },
    },
}
EOF
    fi
    ensure_line "$conf" 'if es.titlebar then es.titlebar(dofile((os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/eswm/kit-titlebar.lua")) end'
}

install_eswm_gestures() {
    local conf="$1"
    # Keep user bindings intact, including the older string syntax.
    if awk '{sub(/--.*/, "")} /es[.]gesture([^[:alnum:]_]|$)/ {found=1} END {exit !found}' "$conf"; then
        return 0
    fi
    if [[ $DRY_RUN -eq 1 ]]; then
        log "[dry-run] would add touchpad gestures to $conf"
        return 0
    fi
    cat >> "$conf" <<'EOF'

-- Touchpad gestures. Older eswm builds only understand string bindings.
if pcall(es.gesture, { fingers = 4, direction = "horizontal", action = "workspace" }) then
	es.gesture({ fingers = 3, direction = "horizontal", mods = "Super", action = "scroll_move" })
	es.gesture({ fingers = 3, direction = "up", mods = "Super", action = "toggle_maximized" })
	es.gesture({ fingers = 3, direction = "down", mods = "Super", action = "toggle_minimize" })
	es.gesture({ fingers = 3, direction = "swipe", action = "move" })
	es.gesture({ fingers = 3, direction = "swipe", mods = "Super+Shift", action = "resize" })
	es.gesture({ fingers = 3, direction = "pinch", mods = "Super", action = "cursor_zoom", mode = "live" })
elseif es.gesture then
	es.gesture("4-finger swipe-left", "focus_workspace_next")
	es.gesture("4-finger swipe-right", "focus_workspace_prev")
	es.gesture("3-finger swipe-left", "cycle_focus_next")
	es.gesture("3-finger swipe-right", "cycle_focus_prev")
	es.gesture("3-finger swipe-up", "toggle_maximized")
	es.gesture("3-finger swipe-down", "toggle_minimize")
end
EOF
}

write_fresh_eswm_config() {
    local conf="$1"
    run mkdir -p "$(dirname "$conf")"
    if [[ $DRY_RUN -eq 1 ]]; then
        log "[dry-run] would write a complete eswm config to $conf"
        return 0
    fi
    local prefix_esc
    prefix_esc="$(printf '%s' "$PREFIX" | sed 's/[#&]/\\&/g')"
    sed "s#__PREFIX__#$prefix_esc#g" > "$conf" <<'EOF'
-- eswm config (created by kit install.sh — edit freely; re-running
-- install.sh keeps this file). Loaded on startup; defines keybinds and
-- autostart via the `es` Lua API. kit detects eswm itself and draws the
-- bar/notch/panels; eswm owns windows, workspaces and keybinds.

local kit_dir = "__PREFIX__"
local kit_shell = kit_dir .. "/shell.qml"
local state_home = os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")
local kit_palette = state_home .. "/quickshell/kit/user/generated/colors.json"

-- Autostart
es.dsp.exec_cmd(kit_dir .. "/run.sh")
es.dsp.exec_cmd("systemctl --user restart xdg-desktop-portal.service xdg-desktop-portal-gtk.service xdg-desktop-portal-wlr.service 2>/dev/null || true")

-- Terminal: Super+Return spawns kitty, falling back to foot when absent
es.dsp.set_terminal("kitty")
es.bind("Super+Return", "spawn_terminal")
es.bind("Super+t", "spawn_terminal")

-- Workspaces
for i = 1, 9 do
	es.bind("Super+" .. i, "switch_workspace", i)
	es.bind("Super+Shift+" .. i, "move_window_to_workspace", i)
end
es.bind("Super+Alt+Left", "focus_workspace_prev")
es.bind("Super+Alt+Right", "focus_workspace_next")

-- Focus / window switching
es.bind("Super+Left", "focus_left")
es.bind("Super+Right", "focus_right")
es.bind("Super+Up", "focus_up")
es.bind("Super+Down", "focus_down")
es.config({ alt_tab_scope = "workspace" })
es.bind("Super+Ctrl+Left", "swap_focused_prev")
es.bind("Super+Ctrl+Right", "swap_focused_next")

-- Window toggles
es.bind("Super+q", "close_window")
es.bind("Super+f", "toggle_fullscreen")
es.bind("Super+d", "toggle_maximized")
es.bind("Super+M", "toggle_minimize")

-- Desktop zoom shares its level with Super + three-finger pinch.
es.bind("Super+equal", "zoom_in")
es.bind("Super+Shift+equal", "zoom_in")
es.bind("Super+plus", "zoom_in")
es.bind("Super+minus", "zoom_out")
es.bind("Super+KP_Add", "zoom_in")
es.bind("Super+KP_Subtract", "zoom_out")

-- kit entry points (qs IPC against its shell.qml)
local function ipc(target, fn)
	return "qs -p " .. kit_shell .. " ipc call " .. target .. " " .. fn
end
es.gesture_cmd("4-finger swipe-up", ipc("search", "workspacesToggle"))
es.bind_cmd("Super+Tab", ipc("search", "workspacesToggle"))
es.bind("Alt+Tab", "alt_tab_next")
es.bind("Alt+Shift+Tab", "alt_tab_prev")
es.bind_cmd("Super+Space", ipc("search", "toggle"))
es.bind_cmd("Super+v", ipc("search", "clipboardToggle"))
es.bind_cmd("Super+Alt+Return", ipc("search", "clipboardToggle"))
es.bind_cmd("Super+Period", ipc("search", "emojiToggle"))
es.bind_cmd("Super+n", ipc("notifications", "toggle"))
es.bind_cmd("Super+a", ipc("sidebarRight", "toggle"))
es.bind_cmd("Super+comma", ipc("wallpaperSelector", "toggle"))
es.bind_cmd("Ctrl+Alt+w", ipc("wallpaperSelector", "toggle"))
es.bind_cmd("Super+r", "qs -p " .. kit_shell .. " reload")
es.bind_cmd("Super+i", kit_dir .. "/scripts/settings/open.sh")
es.bind_cmd("Super+Escape", ipc("session", "toggle"))
es.bind_cmd("Super+l", ipc("lock", "activate"))

-- Common applications
es.bind_cmd("Super+Alt+m", "spotify")
es.bind_cmd("Super+e", "nordend")
es.bind_cmd("Super+w", "helium-browser")

-- Audio and brightness keys
es.bind_cmd("XF86AudioRaiseVolume", "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+")
es.bind_cmd("XF86AudioLowerVolume", "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-")
es.bind_cmd("XF86AudioMute", "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle")

-- Area screenshot (slurp + grim)
es.bind_cmd("Super+Shift+s", "bash " .. kit_dir .. "/scripts/screenshot.sh")

-- Quit eswm
es.bind("Super+Shift+Q", "quit")
es.bind("Super+Alt+Backspace", "quit")

-- Decorations: kit draws its own bar/notch, so eswm's dock is off.
es.dsp.set_border_size(2)
es.dsp.set_outer_gap(10)
es.dsp.set_inner_gap(12)
es.dsp.set_border_color_focused(80, 80, 80, 255)
es.dsp.set_border_color_unfocused(80, 80, 80, 255)
es.dsp.set_titlebar_palette_path(kit_palette)
es.dsp.set_corner_radius(10)
es.dsp.set_decoration_sheen(0.0)
es.dsp.set_maximize_mode("edge")
es.dsp.set_dock_height(0)
es.dsp.set_wm_mode("floating")
es.dsp.set_tiling_layout("dwindle")
es.dsp.set_window_opacity_active(1)
es.dsp.set_window_opacity_inactive(1)
es.config({
	animation = {
		open_ms = 240, close_ms = 180, move_ms = 240, workspace_ms = 160,
		popin_open = 0.96, popin_close = 0.96,
		presence_curve = "ease_out",
	},
})
es.config({
	gestures = {
		swipe_threshold = 8,
		workspace_swipe_distance = 180,
		workspace_swipe_cancel_ratio = 0.0,
		workspace_swipe_min_speed_to_force = 0,
		workspace_swipe_direction_lock_threshold = 8,
		workspace_swipe_create_new = false,
		workspace_swipe_forever = false,
		workspace_swipe_use_r = false,
	},
})
es.config({
	touchpad = {
		tap = true,
		natural_scroll = true,
		speed = 0.0,
		accel_profile = "adaptive",
		force_no_accel = false,
		disable_while_typing = true,
		tap_drag = true,
		drag_lock = false,
		clickfinger = true,
		tap_button_map = "lrm",
		middle_emulation = false,
		scroll_method = "two_finger",
		scroll_button_lock = false,
		scroll_factor = 1.0,
	},
})
es.config({
	pointer = { accel_profile = "flat", force_no_accel = true },
	touchpad = { accel_profile = "adaptive", force_no_accel = false },
	layer_shadow_skip_namespaces = {
		"quickshell", "quickshell:background", "quickshell:btpair",
		"quickshell:desktopIcons", "quickshell:desktopMenu", "quickshell:dock",
		"quickshell:dropshelf", "quickshell:island", "quickshell:islandAway",
		"quickshell:mediaControls", "quickshell:newbar",
		"quickshell:onScreenDisplay", "quickshell:osk", "quickshell:overlay",
		"quickshell:overview", "quickshell:polkit", "quickshell:popup",
		"quickshell:screenCorners", "quickshell:screenframe",
		"quickshell:screenframe-corner", "quickshell:session",
		"quickshell:settings", "quickshell:sidebarRight", "quickshell:wallpaper",
		"quickshell:wallpaperSelector", "quickshell:windowMenu",
	},
})
EOF
    install_eswm_gestures "$conf"
    install_eswm_brightness "$conf"
    install_eswm_titlebar "$conf"
    log "wrote a complete eswm config to $conf"
}

# ESWM replaces the entire layer map on each assignment. Keep custom maps
# and blur settings intact, including an explicit choice to turn blur off.
# The glass settings live in glass.lua beside config.lua: config.lua only
# imports it, and Kit Settings rewrites its two toggle lines (via
# scripts/settings/eswm_glass.py) and reloads eswm.
install_eswm_blur() {
    local conf="$1"
    local glass_file="$(dirname "$conf")/glass.lua"
    if [[ -f "$conf" ]] && awk '{ sub(/--.*/, "") } /glass_layers|kit_frost|backdrop_blur|glass\.lua/ { found=1 } END { exit !found }' "$conf"; then
        log "existing ESWM blur configuration kept"
        return 0
    fi
    if [[ $DRY_RUN -eq 1 ]]; then
        log "[dry-run] would enable 45 px liquid glass backdrop blur for Kit layers in $glass_file"
        return 0
    fi
    cat > "$glass_file" <<'EOF'
-- eswm glass: blur presets, layer map and backdrop blur for Kit surfaces.
-- Imported by config.lua (dofile below). Kit Settings rewrites the two
-- toggles at the top of this file (scripts/settings/eswm_glass.py) and
-- reloads eswm; edit the presets freely, kit only touches the toggles.
local blur_enabled = true
local liquid_glass = true

local glass_config = {
    glass_presets = {
        kit_panel = {
            xray = false,
            inherits = "kitty_glass",
            slab = true,
            layer_blur = false,
            chromatic = 0.09,
            saturation = 1.25,
            contrast = 1,
            specular = 0.85,
            fresnel = 0.7,
            bevel = 0.22,
            noise = 0.075,
        },
        kitty_blur = {
            refraction = 0,
            chromatic = 0,
            specular = 0,
            fresnel = 0,
            bevel = 0,
            noise = 0,
            saturation = 1,
            contrast = 1,
            adaptive_dim = 0,
            adaptive_boost = 0,
        },
        kitty_glass = {
            inherits = "liquid",
            slab = false,
            refraction = 1,
            refraction_spread = 1,
            corner_radius = 22,
            specular = 0.8,
            fresnel = 0.7,
            bevel = 0.3,
            bevel_angle = 315,
            noise = 0,
            chromatic = 0.8,
            saturation = 1.05,
            contrast = 1.05,
            adaptive_dim = 0,
            adaptive_boost = 0,
        },
        liquid = {
            saturation = 2,
            tint = { 23, 23, 26, 20 },
            adaptive_boost = 0.36,
            adaptive_dim = 0.18,
            refraction = 1.0,
            refraction_spread = 1.0,
            chromatic = 0.06,
            specular = 0.45,
            specular_angle = 315,
            fresnel = 0.45,
            bevel = 0.0,
            noise = 0.7,
        },
    },
    glass_layers = {
        ["quickshell:superlauncher"] = "kit_panel",
        ["quickshell:newbar"] = "kit_panel",
        ["quickshell:dock"] = "kit_panel",
        ["quickshell:island"] = "kit_panel",
        ["quickshell:sidebarRight"] = "kit_panel",
        ["quickshell:settings"] = "kit_panel",
        ["quickshell:notificationPopup"] = "kit_panel",
        ["quickshell:desktopMenu"] = "kit_panel",
        ["quickshell:windowMenu"] = "kit_panel",
        ["quickshell:popup"] = "kit_panel",
        ["quickshell:onScreenDisplay"] = "kit_panel",
        ["quickshell:wallpaperSelector"] = "kit_panel",
        ["quickshell:mediaControls"] = "kit_panel",
        ["quickshell:btpair"] = "kit_panel",
        ["quickshell:polkit"] = "kit_panel",
        ["quickshell:osk"] = "kit_panel",
        ["quickshell:session"] = "kit_panel",
        ["quickshell:overview"] = "kit_panel",
        ["quickshell:overlay"] = "kit_panel",
        ["quickshell:reloadPopup"] = "kit_panel",
    },
    glass_apps = { kitty = "kitty_blur" },
    blur_app_ids = { "kitty" },
    glass = { default_preset = "liquid", xray = false },
}

if not blur_enabled then
    glass_config.glass_layers = {}
    glass_config.glass_apps = {}
elseif not liquid_glass then
    for k in pairs(glass_config.glass_layers) do
        glass_config.glass_layers[k] = "kitty_blur"
    end
    glass_config.glass.default_preset = "kitty_blur"
end

return glass_config, blur_enabled and 45 or 0
EOF
    # Tag every line so uninstall removes the whole Lua block.
    sed "s/$/ $TAG/; s#__GLASS_FILE__#$glass_file#" >> "$conf" <<'EOF'
local kit_glass_ok, kit_glass, kit_glass_blur = pcall(dofile, "__GLASS_FILE__")
if not kit_glass_ok then kit_glass = { glass_layers = {} } end
es.dsp.set_backdrop_blur(kit_glass_blur or 0)
es.config(kit_glass)
EOF
    log "enabled 24 px backdrop blur for Kit layers in $glass_file"
}

eswm() {
    local conf="$CFGHOME/eswm/config.lua"
    if [[ ! -f "$conf" ]]; then
        write_fresh_eswm_config "$conf"
        install_eswm_blur "$conf"
        return 0
    fi
    upgrade_file_manager "$conf"
    log "existing eswm config kept — adding any missing kit lines"
    rewrite_kit_paths "$conf"
    upgrade_drawer_binds "$conf"
    upgrade_window_animation "$conf"
    upgrade_eswm_defaults "$conf"
    install_eswm_gestures "$conf"
    install_eswm_brightness "$conf"
    install_eswm_titlebar "$conf"
    # autostart: add only when no kit run.sh exec is already present (a second
    # instance would fight the running shell for the lock/portal roles)
    if grep -qE 'kit/run\.sh|/run\.sh' "$conf" 2>/dev/null; then
        log "an autostart exec already exists in $conf — not adding another"
    else
        ensure_line "$conf" "es.dsp.exec_cmd(\"$PREFIX/run.sh\")"
    fi
    # Quickshell keys instances by the canonical QML path. A config created
    # through a symlink (for example ~/Projects/kit -> ~/Projects/own/kit)
    # otherwise launches the command but cannot find the running shell.
    if [[ $DRY_RUN -eq 0 ]] && [[ -f "$conf" ]]; then
        local shell_path="$PREFIX/shell.qml"
        local shell_path_sed
        local prefix_path_sed
        local old_prefix
        local old_prefix_sed
        shell_path_sed="$(printf '%s' "$shell_path" | sed 's/[\\&|]/\\\\&/g')"
        prefix_path_sed="$(printf '%s' "$PREFIX" | sed 's/[\\&|]/\\\\&/g')"
        old_prefix="$(grep -m1 -E 'es\.dsp\.exec_cmd\("[^"]+/run\.sh"' "$conf" | sed -e 's#.*es\.dsp\.exec_cmd("##' -e 's#/run\.sh".*##' || true)"
        if [[ -z "$old_prefix" ]]; then
            old_prefix="$(grep -m1 '^local kit_dir = ' "$conf" | sed -e 's#.*local kit_dir = "##' -e 's#".*##' || true)"
        fi
        if [[ -z "$old_prefix" ]]; then
            old_prefix="$(grep -m1 '^local shell = ' "$conf" | sed -e 's#.*local shell = "##' -e 's#/shell\\.qml".*##' || true)"
        fi
        old_prefix_sed="$(printf '%s' "$old_prefix" | sed 's/[\\&|]/\\\\&/g')"
        if [[ -n "$old_prefix" ]]; then
            sed \
                -e "s|\"$old_prefix_sed/|\"$prefix_path_sed/|g" \
                -e "s| $old_prefix_sed/| $prefix_path_sed/|g" \
                "$conf" > "$conf.kit-tmp" && mv "$conf.kit-tmp" "$conf"
        fi
        sed -E \
            -e "s|qs -p [^\" ]+/shell\\.qml|qs -p $shell_path_sed|g" \
            -e "s|local shell = \"[^\"]+/shell\\.qml\"|local shell = \"$shell_path_sed\"|g" \
            -e "s|[^\" ]+/scripts/settings/open\\.sh|$prefix_path_sed/scripts/settings/open.sh|g" \
            "$conf" > "$conf.kit-tmp" && mv "$conf.kit-tmp" "$conf"
    fi
    # Older installs bound the launcher keys to the external vicinae program
    # through kit's old vicinae-launch.sh and autostarted its server. That
    # program is gone — the launcher is built into the shell now and the
    # script it called no longer exists — so drop those binds and the
    # autostart (tagged or hand-written alike; dead keys help nobody) and
    # bind the keys over the shell's `search` IPC below instead. The awk
    # handles a bind_cmd( split over lines (opener buffered, closer
    # swallowed) so no half-bind is left behind.
    if [[ $DRY_RUN -eq 0 ]] && grep -Eq 'vicinae-launch\.sh|vicinae server' "$conf"; then
        awk '
            skip { if (/^[[:space:]]*\)/) skip = 0; next }
            pending {
                block = block $0 "\n"
                if (/vicinae-launch\.sh|vicinae server/) { pending = 0; skip = 1; next }
                if (/^[[:space:]]*\)/) { print buf; printf "%s", block; pending = 0; next }
                next
            }
            /bind_cmd\([[:space:]]*$/ { buf = $0; block = ""; pending = 1; next }
            /vicinae-launch\.sh|vicinae server/ { next }
            { print }
            END { if (pending) { print buf; printf "%s", block } }
        ' "$conf" > "$conf.kit-tmp" && mv "$conf.kit-tmp" "$conf"
        log "removed vicinae launcher binds/autostart from $conf (the Super launcher is built in now)"
    fi
    # An older kit install bound Super+Space to the shell's own palette over IPC;
    # drop that tagged line rather than bind the key twice (an untagged line of
    # the person's own is theirs to move).
    if [[ $DRY_RUN -eq 0 ]] && grep -Fq 'ipc call search open' "$conf"; then
        awk -v pat='ipc call search open' -v tag="$TAG" \
            'index($0, pat) && index($0, tag) { next } { print }' \
            "$conf" > "$conf.kit-tmp" && mv "$conf.kit-tmp" "$conf"
        log "removed the old kit Super+Space palette bind from $conf"
    fi
    # The Super launcher is built into the shell: bind over its `search` IPC
    # (toggle = apps, clipboardToggle, emojiToggle; symbolsToggle is the
    # shell's overviewSymbolsToggle shortcut on Hyprland).
    ensure_bind "$conf" "Super+Space" "es.bind_cmd(\"Super+Space\", \"qs -p $PREFIX/shell.qml ipc call search toggle\")"
    ensure_bind "$conf" "Super+v" "es.bind_cmd(\"Super+v\", \"qs -p $PREFIX/shell.qml ipc call search clipboardToggle\")"
    ensure_bind "$conf" "Super+Alt+Return" "es.bind_cmd(\"Super+Alt+Return\", \"qs -p $PREFIX/shell.qml ipc call search clipboardToggle\")"
    ensure_bind "$conf" "Super+Period" "es.bind_cmd(\"Super+Period\", \"qs -p $PREFIX/shell.qml ipc call search emojiToggle\")"
    ensure_bind "$conf" "Super+n" "es.bind_cmd(\"Super+n\", \"qs -p $PREFIX/shell.qml ipc call notifications toggle\")"
    ensure_bind "$conf" "Super+a" "es.bind_cmd(\"Super+a\", \"qs -p $PREFIX/shell.qml ipc call sidebarRight toggle\")"
    ensure_bind "$conf" "Super+comma" "es.bind_cmd(\"Super+comma\", \"qs -p $PREFIX/shell.qml ipc call wallpaperSelector toggle\")"
    ensure_bind "$conf" "Ctrl+Alt+w" "es.bind_cmd(\"Ctrl+Alt+w\", \"qs -p $PREFIX/shell.qml ipc call wallpaperSelector toggle\")"
    ensure_bind "$conf" "Super+r" "es.bind_cmd(\"Super+r\", \"qs -p $PREFIX/shell.qml reload\")"
    upgrade_screenshot_bind "$conf" \
        "es.bind_cmd(\"Super+Shift+s\", \"$PREFIX/scripts/screenshot-frozen.sh\")" \
        "es.bind_cmd(\"Super+Shift+s\", \"bash $PREFIX/scripts/screenshot.sh\")"
    upgrade_screenshot_bind "$conf" \
        "es.bind_cmd(\"Super+Shift+s\", \"bash $PREFIX/scripts/screenshot-frozen.sh\")" \
        "es.bind_cmd(\"Super+Shift+s\", \"bash $PREFIX/scripts/screenshot.sh\")"
    ensure_bind "$conf" "Super+Shift+s" "es.bind_cmd(\"Super+Shift+s\", \"bash $PREFIX/scripts/screenshot.sh\")"
    # Older generated configs restarted only the broker + gtk portal at
    # autostart, leaving a stale wlr capture backend after a compositor
    # switch. Add wlr to that line when it is still the old spelling.
    upgrade_screenshot_bind "$conf" \
        "xdg-desktop-portal.service xdg-desktop-portal-gtk.service 2>/dev/null" \
        "xdg-desktop-portal.service xdg-desktop-portal-gtk.service xdg-desktop-portal-wlr.service 2>/dev/null"
    # No wlr restart line at all (hand-written or older config): add the
    # autostart outright, so a stale capture backend cannot survive login.
    if ! grep -qF "xdg-desktop-portal-wlr.service" "$conf"; then
        ensure_line "$conf" "es.dsp.exec_cmd(\"systemctl --user restart xdg-desktop-portal.service xdg-desktop-portal-gtk.service xdg-desktop-portal-wlr.service 2>/dev/null || true\")"
    fi
    ensure_bind "$conf" "Super+i" "es.bind_cmd(\"Super+i\", \"$PREFIX/scripts/settings/open.sh\")"
    ensure_bind "$conf" "Super+Escape" "es.bind_cmd(\"Super+Escape\", \"qs -p $PREFIX/shell.qml ipc call session toggle\")"
    ensure_bind "$conf" "Super+l" "es.bind_cmd(\"Super+l\", \"qs -p $PREFIX/shell.qml ipc call lock activate\")"
    # A few older binds use the script path directly instead of the shell
    # variable; normalize those after all legacy-bind upgrades have run.
    if [[ $DRY_RUN -eq 0 ]] && [[ -n "${old_prefix:-}" ]]; then
        sed \
            -e "s|\"$old_prefix_sed/|\"$prefix_path_sed/|g" \
            -e "s| $old_prefix_sed/| $prefix_path_sed/|g" \
            -e "s|^$prefix_path_sed$|es.dsp.exec_cmd(\"$prefix_path_sed/run.sh\")|" \
            "$conf" > "$conf.kit-tmp" && mv "$conf.kit-tmp" "$conf"
    fi
    install_eswm_blur "$conf"
    # window animations: macOS-like timing (open 240ms, close 180ms,
    # move 240ms, workspace 220ms) with a restrained 96% pop-in.
    if grep -q "animation" "$conf"; then
        log "an animation config already exists in $conf — left alone"
    else
        ensure_line "$conf" "es.config({ animation = { open_ms = 240, close_ms = 180, move_ms = 240, workspace_ms = 160, popin_open = 0.96, popin_close = 0.96, presence_curve = \"ease_out\" } })"
    fi
    if ! grep -q "workspace_swipe_distance" "$conf"; then
        ensure_line "$conf" "es.config({ gestures = { swipe_threshold = 8, workspace_swipe_distance = 180, workspace_swipe_cancel_ratio = 0.0, workspace_swipe_min_speed_to_force = 0, workspace_swipe_direction_lock_threshold = 8, workspace_swipe_create_new = false, workspace_swipe_forever = false, workspace_swipe_use_r = false } })"
    fi
    if ! grep -q "natural_scroll = true" "$conf"; then
        ensure_line "$conf" "es.config({ touchpad = { tap = true, natural_scroll = true, speed = 0.0, accel_profile = \"adaptive\", force_no_accel = false, disable_while_typing = true, tap_drag = true, drag_lock = false, clickfinger = true, tap_button_map = \"lrm\", middle_emulation = false, scroll_method = \"two_finger\", scroll_button_lock = false, scroll_factor = 1.0 } })"
    fi
}

uninstall_compositors() {
    local conf="$CFGHOME/eswm/config.lua"
    strip_tagged "$conf"
    if [[ -f "$conf" ]] && head -1 "$conf" | grep -q 'created by kit install.sh'; then
        log "note: $conf was created by this installer and left in place (remove it by hand if unwanted)"
    fi
    # Portal-wlr chooser configs kit wrote (exactly the shipped shape, nothing
    # the person edited afterwards) go with the install; anything else stays.
    local dir="${XDG_CONFIG_HOME:-$HOME/.config}/xdg-desktop-portal-wlr" f
    for f in config eswm; do
        f="$dir/$f"
        [[ -f "$f" ]] || continue
        if [[ $(grep -cvE '^[[:space:]]*(\[screencast\]|chooser_type=simple|chooser_cmd=(/usr/lib/eswm/portal-chooser\.sh|.*/scripts/portal-wlr-chooser\.sh)|$)' "$f") -eq 0 ]]; then
            run rm -f "$f" && log "removed kit-written portal config $f"
        else
            log "note: $f was edited after kit wrote it — left in place"
        fi
    done
    log "user config (~/.config/kit) and state were left alone"
}

# ---------------------------------------------------------------- start
maybe_start() {
    if [[ "$PREFIX" != "$SRC" ]] && pgrep -f "qs -p $SRC/shell.qml" >/dev/null 2>&1; then
        log "stopping the source-tree Kit shell so ESwm uses $PREFIX"
        run qs kill -p "$SRC/shell.qml" || warn "could not stop the source-tree Kit shell"
    fi
    if pgrep -f "qs -p $PREFIX/shell.qml" >/dev/null 2>&1; then
        log "restarting kit from $PREFIX so the refreshed files are loaded"
        run qs kill -p "$PREFIX/shell.qml" || warn "could not stop the old Kit shell"
    fi
    if [[ -n "${WAYLAND_DISPLAY:-}" ]]; then
        log "starting kit from $PREFIX"
        run "$PREFIX/run.sh" -d
        return 0
    fi
    if [[ $START -eq 1 ]] && command -v eswm >/dev/null 2>&1; then
        case "$(tty 2>/dev/null || true)" in
            /dev/tty[0-9]*)
                log "starting eswm (kit autostarts from its config)"
                # A bare TTY login has no session-bus address; export the
                # standard path so eswm's children (the shell, portals) can reach it.
                if [[ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ]]; then
                    export DBUS_SESSION_BUS_ADDRESS="unix:path=${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/bus"
                fi
                if [[ $DRY_RUN -eq 1 ]]; then
                    log "[dry-run] would exec eswm"
                else
                    exec eswm
                fi
                return 0 ;;
        esac
    fi
    log "not starting kit now (no graphical session detected). Start eswm (TTY: login, then 'eswm';"
    log "or pick eswm in your display manager) and kit autostarts, or run: $PREFIX/run.sh -d"
}

# ---------------------------------------------------------------- main
if [[ $UNINSTALL -ne 1 ]]; then
    install_deps
    install_nordend
fi

if [[ $UNINSTALL -eq 1 ]]; then
    uninstall_files
    uninstall_compositors
    log "done (config/state kept; remove ~/.config/kit by hand if unwanted)"
    exit 0
fi

install_files
install_fonts
install_venv
install_app_themes
install_portal_wlr_config

want_eswm=0
case "$COMPOSITOR" in
    eswm) want_eswm=1 ;;
    none) log "no compositor wiring (--compositor=none)" ;;
esac

if [[ $want_eswm -eq 1 ]]; then
    run bash "$PREFIX/scripts/overview/build.sh" || warn "Overview capture requires wayland-protocols, wayland-scanner, wayland-client, Qt6Gui, Qt6Quick, Qt6Concurrent and a C++20 compiler"
fi
[[ $want_eswm -eq 1 ]] && eswm

maybe_start

if [[ $want_eswm -eq 1 ]] && command -v esctl >/dev/null 2>&1; then
    if [[ $DRY_RUN -eq 1 ]]; then
        log "[dry-run] esctl reload"
    else
        esctl reload >/dev/null 2>&1 || warn "could not reload ESwm config; restart ESwm to apply the new binds"
    fi
fi

esw_word="skipped"
[[ $want_eswm -eq 1 ]] && esw_word="configured"
cat <<EOF

Kit installed to $PREFIX
Dependencies: see the log above (kit draws its own wallpaper; no awww needed)

Compositor: eswm $esw_word (Hyprland config untouched)
Picker: Super+, (eswm also Ctrl+Alt+W) opens Kit's wallpaper selector
Launcher: Super (built in) - eswm Super+Space / Super+V (clipboard) / Super+. (emoji)
Panels: Super+N notifications / Super+A control panel
Screen sharing: portal-wlr chooser config checked (see log); a stale ~/.config/xdg-desktop-portal/eswm-portals.conf without ScreenCast=wlr empties the share picker

Start / restart it with:  $PREFIX/run.sh -d
Stop it with:             qs kill -p $PREFIX/shell.qml
First run creates ~/.config/kit/config.json with defaults (bundled wallpaper).
eswm reads its config at startup: restart the session to pick up changes.
EOF
