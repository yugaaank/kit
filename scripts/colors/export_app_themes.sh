#!/usr/bin/env bash
# Export the generated wallpaper palette to GTK and KDE/Qt applications.
set -euo pipefail

colors_file="${1:?usage: export_app_themes.sh colors.json}"
config_file="${XDG_CONFIG_HOME:-$HOME/.config}/kit/config.json"

json() { jq -r --arg fallback "$2" ".${1} // \$fallback" "$colors_file"; }
enabled() {
    [[ -f "$config_file" ]] || { printf 'true\n'; return; }
    jq -r ".${1} != false" "$config_file"
}

[[ "$(enabled 'appearance.wallpaperTheming.enableAppsAndShell')" == true ]] || exit 0

background="$(json background '#111111')"
surface_low="$(json 'surface_container_low // .surfaceContainerLow' "$background")"
surface="$(json 'surface_container // .surfaceContainer' "$surface_low")"
surface_high="$(json 'surface_container_high // .surfaceContainerHigh' "$surface")"
surface_highest="$(json 'surface_container_highest // .surfaceContainerHighest' "$surface_high")"
primary="$(json primary '#B8C8FF')"
primary_container="$(json primaryContainer '#29406F')"
on_surface="$(json onSurface '#E7E1E1')"
on_surface_variant="$(json onSurfaceVariant '#CFC4C4')"
on_primary="$(json onPrimary '#102F50')"
error="$(json error '#FFB4AB')"

data_home="${XDG_DATA_HOME:-$HOME/.local/share}"
theme_dir="$data_home/themes/Kit-Wallpaper"
mkdir -p "$theme_dir/gtk-3.0" "$theme_dir/gtk-4.0"

# Keep the installed GTK theme's widgets and icons; these rules only replace its
# palette. GTK reads both files when Kit-Wallpaper is selected.
cat > "$theme_dir/gtk-3.0/gtk.css" <<EOF
@define-color theme_bg_color $background;
@define-color theme_fg_color $on_surface;
@define-color theme_base_color $background;
@define-color theme_text_color $on_surface;
@define-color theme_selected_bg_color $primary;
@define-color theme_selected_fg_color $on_primary;
@define-color insensitive_bg_color $surface_low;
@define-color insensitive_fg_color $on_surface_variant;
@define-color borders $surface_highest;
@define-color accent_bg_color $primary;
@define-color accent_fg_color $on_primary;
@define-color destructive_action_bg_color $error;
@define-color destructive_action_fg_color $on_primary;
@define-color link_color $primary;
@define-color success_color $primary;
@import url("file:///usr/share/themes/adw-gtk3-dark/gtk-3.0/gtk.css");
window, dialog, popover, menu, tooltip { background-color: $surface; color: $on_surface; }
entry, spinbutton, combobox, scale trough, notebook, list, view { background-color: $surface_low; color: $on_surface; }
selection { background-color: $primary; color: $on_primary; }
button:hover, modelbutton:hover, menuitem:hover { background-color: $surface_high; }
EOF

cat > "$theme_dir/gtk-4.0/gtk.css" <<EOF
@define-color accent_bg_color $primary;
@define-color accent_fg_color $on_primary;
@define-color destructive_action_bg_color $error;
@define-color destructive_action_fg_color $on_primary;
@define-color success_color $primary;
@define-color warning_color $primary;
@define-color error_color $error;
@define-color link_color $primary;
@define-color window_bg_color $background;
@define-color window_fg_color $on_surface;
@define-color view_bg_color $background;
@define-color view_fg_color $on_surface;
@define-color headerbar_bg_color $surface;
@define-color headerbar_fg_color $on_surface;
@define-color card_bg_color $surface_low;
@define-color popover_bg_color $surface;
@define-color popover_fg_color $on_surface;
@import url("file:///usr/share/themes/adw-gtk3-dark/gtk-4.0/gtk-dark.css");
window, dialog, popover, menu, tooltip { background-color: $surface; color: $on_surface; }
entry, spinbutton, dropdown, list, row, view { background-color: $surface_low; color: $on_surface; }
selection, *:selected, checkbutton:checked, radio:checked { background-color: $primary; color: $on_primary; }
button:hover, menubutton:hover, list row:hover { background-color: $surface_high; }
*:disabled { color: $on_surface_variant; }
EOF

# GTK loads user CSS above the theme. Preserve the previous file or symlink
# beside the wrapper so relative asset paths continue to work.
for version in 3 4; do
gtk_dir="${XDG_CONFIG_HOME:-$HOME/.config}/gtk-$version.0"
mkdir -p "$gtk_dir"
(
    cd "$gtk_dir"
    tmp=$(mktemp .kit-palette.XXXXXX)
    cat > "$tmp" <<EOF
@define-color accent_bg_color $primary;
@define-color accent_color $primary;
@define-color accent_fg_color $on_primary;
@define-color window_bg_color $surface_low;
@define-color window_fg_color $on_surface;
@define-color view_bg_color $surface_low;
@define-color headerbar_bg_color $surface;
@define-color sidebar_bg_color $surface;
@define-color theme_bg_color $surface_low;
@define-color theme_base_color $surface_low;
@define-color theme_fg_color $on_surface;
@define-color theme_text_color $on_surface;
@define-color theme_selected_bg_color $primary;
@define-color theme_selected_fg_color $on_primary;
window.background, .background:backdrop, .view, treeview.view, list, iconview {
  background-color: $surface_low;
  color: $on_surface;
}
headerbar, .sidebar, .sidebar list, .navigation-sidebar, treeview header button {
  background-image: none;
  background-color: $surface;
  color: $on_surface;
}
entry, searchentry, popover.background {
  background-color: $surface_high;
  color: $on_surface;
}
.view:selected, treeview.view:selected, list > row:selected, .sidebar row:selected {
  background-color: $primary;
  color: $on_primary;
}
EOF
    if [[ $version == 4 ]]; then
        cat >> "$tmp" <<EOF
:root {
  --accent-color: $primary;
  --accent-bg-color: $primary;
  --accent-fg-color: $on_primary;
  --window-bg-color: $surface_low;
  --window-fg-color: $on_surface;
  --view-bg-color: $surface_low;
  --view-fg-color: $on_surface;
  --sidebar-bg-color: $surface;
  --headerbar-bg-color: $surface;
  --card-bg-color: $surface_high;
  --popover-bg-color: $surface_high;
  --sidebar-fg-color: $on_surface;
  --headerbar-fg-color: $on_surface;
}
.nautilus-window .background, .nautilus-window .view,
.nautilus-window columnview > listview {
  background-color: $surface_low;
  color: $on_surface;
}
.nautilus-window .sidebar-pane, .nautilus-window headerbar {
  background-color: $surface;
  color: $on_surface;
}
.nautilus-window .sidebar-pane placessidebar .navigation-sidebar:not(.view) > row:selected,
.nautilus-window .navigation-sidebar > row:selected {
  color: $primary;
  background-color: alpha($primary, 0.14);
}
EOF
    fi
    mv -f "$tmp" kit-palette.css
    if ! grep -qF 'url("kit-palette.css")' gtk.css 2>/dev/null; then
        if [[ -e gtk.css || -L gtk.css ]]; then
            [[ ! -e gtk-before-kit.css && ! -L gtk-before-kit.css ]] || exit 1
            mv gtk.css gtk-before-kit.css
        fi
        {
            if [[ -f gtk-before-kit.css ]]; then
                printf '%s\n' '@import url("gtk-before-kit.css");'
            fi
            printf '%s\n' '@import url("kit-palette.css");'
        } > gtk.css
    fi
)
done

if command -v gsettings >/dev/null 2>&1; then
    gsettings set org.gnome.desktop.interface gtk-theme Kit-Wallpaper || true
    gsettings set org.gnome.desktop.interface color-scheme prefer-dark || true
    accent_name="$(python3 - "$primary" <<'PY'
import colorsys
import sys

value = sys.argv[1].lstrip('#')
r, g, b = (int(value[i:i + 2], 16) / 255 for i in (0, 2, 4))
hue, saturation, lightness = colorsys.rgb_to_hsv(r, g, b)
if saturation < 0.12:
    name = 'slate'
else:
    hues = dict(red=0, orange=26, yellow=52, green=125, teal=175, blue=215, purple=275, pink=330)
    name = min(hues, key=lambda key: abs((hue * 360 - hues[key] + 180) % 360 - 180))
print(name)
PY
)"
    gsettings set org.gnome.desktop.interface accent-color "$accent_name" || true
fi

if [[ "$(enabled 'appearance.wallpaperTheming.enableQtApps')" == true ]]; then
    kde_dir="$data_home/color-schemes"
    mkdir -p "$kde_dir"
    cat > "$kde_dir/Kit-Wallpaper.colors" <<EOF
[ColorEffects:Disabled]
Color=$on_surface_variant
ColorAmount=0
ColorEffect=0
IntensityAmount=0
IntensityEffect=0

[Colors:Button]
BackgroundNormal=$surface_high
BackgroundAlternate=$surface
ForegroundActive=$primary
ForegroundInactive=$on_surface_variant
ForegroundNormal=$on_surface
ForegroundPositive=$primary
ForegroundNegative=$error

[Colors:Selection]
BackgroundNormal=$primary
BackgroundAlternate=$primary_container
ForegroundNormal=$on_primary
ForegroundInactive=$on_primary

[Colors:View]
BackgroundNormal=$surface_low
BackgroundAlternate=$surface
ForegroundNormal=$on_surface
ForegroundInactive=$on_surface_variant
ForegroundPositive=$primary
ForegroundNegative=$error

[Colors:Window]
BackgroundNormal=$surface
BackgroundAlternate=$surface_high
ForegroundNormal=$on_surface
ForegroundInactive=$on_surface_variant
ForegroundActive=$primary

[Colors:Header]
BackgroundNormal=$surface
ForegroundNormal=$on_surface
ForegroundInactive=$on_surface_variant

[Colors:Tooltip]
BackgroundNormal=$surface_high
ForegroundNormal=$on_surface

[General]
ColorScheme=Kit-Wallpaper
Name=Kit Wallpaper
shadeSortColumn=true
EOF

    if command -v plasma-apply-colorscheme >/dev/null 2>&1; then
        plasma-apply-colorscheme Kit-Wallpaper >/dev/null 2>&1 || true
    fi
    # Outside Plasma, selecting a name alone leaves the system palette unchanged.
    if writer=$(command -v kwriteconfig6 || command -v kwriteconfig5); then
        while IFS='=' read -r key value; do
            case "$key" in
                \[*\]) group="${key:1:-1}" ;;
                ''|Name|shadeSortColumn) continue ;;
                *) "$writer" --file kdeglobals --group "$group" --key "$key" "$value" ;;
            esac
        done < "$kde_dir/Kit-Wallpaper.colors"
        if command -v kate >/dev/null; then
            "$writer" --file katerc --group UiSettings --key ColorScheme Kit-Wallpaper
        fi
    fi
fi
