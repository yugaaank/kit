#!/usr/bin/env python3
"""Map the bundled colour schemes to the shell's existing palette roles."""
import argparse
import json
import os
from pathlib import Path
import re
import tempfile

CATALOG = Path(__file__).resolve().parents[2] / "assets" / "color-schemes.json"
DEFAULT = "catppuccin-mocha"


def load_schemes():
    schemes = json.loads(CATALOG.read_text())
    required = {"background", "lowest", "low", "surface", "high", "highest",
                "foreground", "muted", "outline", "primary", "secondary", "tertiary", "error", "success"}
    for key, scheme in schemes.items():
        if not re.fullmatch(r"[a-z0-9-]+", key) or set(scheme["colors"]) != required:
            raise ValueError(f"Invalid colour scheme: {key}")
        if len(scheme["match"]) != 4 or len(scheme["terminal"]) != 16 or not all(
                re.fullmatch(r"#[0-9a-fA-F]{6}", color)
                for color in [*scheme["colors"].values(), *scheme["terminal"], *scheme["match"]]):
            raise ValueError(f"Invalid colours in {key}")
    return schemes


def palette(scheme):
    c = scheme["colors"]
    roles = {
        "background": "background", "onBackground": "foreground",
        "surface": "background", "surfaceDim": "lowest", "surfaceBright": "highest",
        "surfaceContainerLowest": "lowest", "surfaceContainerLow": "low",
        "surfaceContainer": "surface", "surfaceContainerHigh": "high",
        "surfaceContainerHighest": "highest", "surfaceVariant": "high",
        "onSurface": "foreground", "onSurfaceVariant": "muted",
        "inverseSurface": "foreground", "inverseOnSurface": "background",
        "outline": "outline", "outlineVariant": "highest",
        "shadow": "lowest", "scrim": "lowest", "surfaceTint": "primary",
        "inversePrimary": "primary",
    }
    result = {role: c[token] for role, token in roles.items()}
    for role in ("primary", "secondary", "tertiary", "error", "success"):
        title = role.capitalize()
        result.update({role: c[role], f"on{title}": c["lowest"],
                       f"{role}Container": c["surface"], f"on{title}Container": c[role]})
        if role in ("primary", "secondary", "tertiary"):
            result.update({f"{role}Fixed": c[role], f"{role}FixedDim": c[role],
                           f"on{title}Fixed": c["lowest"],
                           f"on{title}FixedVariant": c["background"]})
    result.update({f"term{i}": color for i, color in enumerate(scheme["terminal"])})
    result.update(terminalBackground=c["background"], terminalForeground=c["foreground"])
    return {re.sub(r"(?<!^)(?=[A-Z])", "_", key).lower(): value for key, value in result.items()}


def atomic_json(path, value):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, temporary = tempfile.mkstemp(prefix=f".{path.name}.", dir=path.parent)
    try:
        with os.fdopen(fd, "w") as stream:
            json.dump(value, stream, indent=2, sort_keys=True)
            stream.write("\n")
        os.replace(temporary, path)
    finally:
        if os.path.exists(temporary):
            os.unlink(temporary)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--theme")
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    try:
        schemes = load_schemes()
        theme = args.theme
        if theme is None:
            config = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "kit/config.json"
            settings = json.loads(config.read_text()) if config.exists() else {}
            theme = settings.get("appearance", {}).get("palette", {}).get("preset", DEFAULT)
        if theme not in schemes:
            raise ValueError(f"Unknown colour scheme: {theme}")
        colors = palette(schemes[theme])
        atomic_json(args.output, colors)
        if args.output.name == "colors.json":
            atomic_json(args.output.with_name("colors-lock.json"), colors)
    except (OSError, ValueError, KeyError, TypeError) as error:
        parser.exit(1, f"presets: {error}\n")


if __name__ == "__main__":
    main()
