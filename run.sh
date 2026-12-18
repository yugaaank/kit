#!/usr/bin/env bash
# Run the standalone shell. The QML files import `qs.*` modules; Quickshell
# registers that name only for configs found in its search paths, so this
# project registers it explicitly: the `qs` symlink at the root plus the
# per-directory qmldir files, with this folder on QML_IMPORT_PATH.
# Extra qs arguments pass through, e.g.  ./run.sh -d   (daemonised)
# Stop with:  qs kill -p "$PWD/shell.qml"
set -u
cd -P -- "$(dirname -- "$0")"
export KIT_SHELL="$PWD"
export QML_IMPORT_PATH="$PWD/vendor/qml:$PWD${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}"
exec qs -p "$PWD/shell.qml" "$@"
