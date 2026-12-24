#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
bash build-keys.sh
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
base=$(pkg-config --variable=pkgdatadir wayland-protocols)/staging
for name in ext-foreign-toplevel-list ext-image-capture-source ext-image-copy-capture; do
    xml="$base/$name/$name-v1.xml"
    wayland-scanner client-header "$xml" "$tmp/$name.h"
    wayland-scanner private-code "$xml" "$tmp/$name.c"
    cc -fPIC $(pkg-config --cflags wayland-client) -c "$tmp/$name.c" -o "$tmp/$name.o"
done
c++ -std=c++20 -fPIC -O2 -Wall -Wextra -I"$tmp" preview.cpp "$tmp"/*.o \
    $(pkg-config --cflags --libs Qt6Gui wayland-client) -o "$tmp/es-preview"
install -m755 "$tmp/es-preview" es-preview
"$(pkg-config --variable=libexecdir Qt6Core)/moc" $(pkg-config --cflags Qt6Quick) plugin.cpp -o "$tmp/plugin.moc"
c++ -std=c++20 -fPIC -shared -O2 -Wall -Wextra -I"$tmp" plugin.cpp "$tmp"/*.o \
    $(pkg-config --cflags --libs Qt6Quick Qt6Concurrent wayland-client) -o "$tmp/libesframes.so"
install -m755 "$tmp/libesframes.so" frames/libesframes.so.new
mv -f frames/libesframes.so.new frames/libesframes.so
