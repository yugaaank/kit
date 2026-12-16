#!/usr/bin/env bash
# Run the standalone shell. The QML files import `qs.*` modules; Quickshell
# registers that name only for configs found in its search paths, so this
# project registers it explicitly: the `qs` symlink at the root plus the
# per-directory qmldir files, with this folder on QML_IMPORT_PATH.
# Extra qs arguments pass through, e.g.  ./run.sh -d   (daemonised)
# Stop with:  qs kill -p "$PWD/shell.qml"
set -u
cd "$(dirname "$0")"
export KIT_SHELL="$PWD"
export QML_IMPORT_PATH="$PWD/vendor/qml:$PWD${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}"
# The root `qs` symlink (to this directory, for the QML imports) must never
# be picked as the quickshell binary: with this directory on the search path
# (a `.` or empty PATH entry, the cwd after the cd above) a plain `exec qs`
# can land on it and fail with "qs: Is a directory". Take the first regular
# executable file named qs on PATH instead (symlink-to-directory fails -f).
QS_BIN=""
IFS=: read -r -a _path_parts <<< "$PATH"
for _d in "${_path_parts[@]}"; do
    _candidate="${_d:-$PWD}/qs"
    if [[ -f "$_candidate" && -x "$_candidate" ]]; then
        QS_BIN="$_candidate"
        break
    fi
done
exec "${QS_BIN:-qs}" -p "$PWD/shell.qml" "$@"
