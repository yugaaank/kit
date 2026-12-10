#!/usr/bin/env python3
"""Regenerate the per-directory `qmldir` files that register `qs.*` modules.

Quickshell registers `qs` only for configs in its own search paths, and the
QML in this tree imports `qs.modules.…` explicitly, so `run.sh` puts this
folder on QML_IMPORT_PATH and every directory holding QML carries a qmldir
naming it `qs.<relative path>`. Re-run this after adding, removing or
reclassifying (singleton vs component) a QML file:

    python3 scripts/gen_qmldirs.py
"""
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def main() -> int:
    written = 0
    for dirpath, dirnames, filenames in os.walk(ROOT):
        dirnames[:] = [d for d in dirnames if d != ".git" and not d.startswith(".")]
        qmls = sorted(f for f in filenames if f.endswith(".qml"))
        if not qmls:
            continue
        rel = os.path.relpath(dirpath, ROOT)
        module = "qs" if rel == "." else "qs." + rel.replace(os.sep, ".")
        lines = [f"module {module}"]
        for name in qmls:
            type_name = name[: -len(".qml")]
            with open(os.path.join(dirpath, name), encoding="utf-8", errors="replace") as fh:
                singleton = any(
                    line.strip() == "pragma Singleton" for line in fh
                )
            prefix = "singleton " if singleton else ""
            lines.append(f"{prefix}{type_name} 1.0 {name}")
        with open(os.path.join(dirpath, "qmldir"), "w", encoding="utf-8") as fh:
            fh.write("\n".join(lines) + "\n")
        written += 1
    print(f"wrote {written} qmldir files")
    return 0


if __name__ == "__main__":
    sys.exit(main())
