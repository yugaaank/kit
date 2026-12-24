#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
"$(pkg-config --variable=libexecdir Qt6Core)/moc" $(pkg-config --cflags Qt6Qml) switchkeys.cpp -o "$tmp/switchkeys.moc"
c++ -std=c++20 -fPIC -shared -O2 -Wall -Wextra -I"$tmp" switchkeys.cpp \
    $(pkg-config --cflags --libs Qt6Qml Qt6Gui) -o "$tmp/libesswitchkeys.so"
install -m755 "$tmp/libesswitchkeys.so" keys/libesswitchkeys.so.new
mv -f keys/libesswitchkeys.so.new keys/libesswitchkeys.so
