#!/usr/bin/env python3
"""Group wallpapers by perceptual colour similarity, moving library files into theme folders."""
import argparse
import ctypes
import errno
import fcntl
import hashlib
import io
import json
import math
import os
from pathlib import Path
import subprocess

from PIL import Image, ImageOps
from presets import atomic_json, load_schemes

EXTENSIONS = {".jpg", ".jpeg", ".png", ".webp", ".avif", ".bmp", ".gif", ".svg",
              ".mp4", ".webm", ".mkv", ".mov"}
VIDEOS = {".mp4", ".webm", ".mkv", ".mov"}


def lab(rgb):
    linear = [v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4
              for v in (channel / 255 for channel in rgb)]
    r, g, b = linear
    xyz = [(0.4124564*r + 0.3575761*g + 0.1804375*b) / 0.95047,
           0.2126729*r + 0.7151522*g + 0.0721750*b,
           (0.0193339*r + 0.1191920*g + 0.9503041*b) / 1.08883]
    x, y, z = [v ** (1/3) if v > 216/24389 else (24389/27*v + 16)/116 for v in xyz]
    return (116*y - 16, 500*(x-y), 200*(y-z))


def scheme_samples(schemes):
    return {key: [lab(tuple(bytes.fromhex(color[1:])))
                  for color in [*scheme["match"], *[scheme["colors"][role] for role in
                              ("background", "primary", "secondary", "tertiary", "foreground")]]]
            for key, scheme in schemes.items()}


def classify(path, samples):
    if path.suffix.lower() == ".svg":
        return "shared"
    if path.suffix.lower() in VIDEOS:
        # ffmpeg already supplies the shell's video wallpaper stills. No decoder is required for presets.
        try:
            frame = subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-i", str(path),
                                    "-frames:v", "1", "-vf", "scale=96:96:force_original_aspect_ratio=decrease",
                                    "-f", "image2pipe", "-vcodec", "png", "pipe:1"],
                                   capture_output=True, timeout=15, check=True)
        except (OSError, subprocess.SubprocessError):
            return "shared"
        source = io.BytesIO(frame.stdout)
    else:
        source = path
    with Image.open(source) as original:
        image = ImageOps.exif_transpose(original).convert("RGB")
        image.thumbnail((96, 96), Image.Resampling.BOX)
        quantized = image.quantize(colors=16)
        colors = quantized.getpalette()
        pixels = [(count, lab(colors[index*3:index*3+3]))
                  for count, index in quantized.getcolors()]
    # Lab separates brightness from the warm/cool and green/red axes. Give
    # saturated accents extra weight without discarding the dominant background.
    def chroma(color):
        return math.hypot(color[1], color[2])

    if all(chroma(color) < 2 for _, color in pixels):
        return "zenbones"

    def distance(left, right):
        light, a, b = (x - y for x, y in zip(left, right))
        return math.sqrt((light * 0.65) ** 2 + a*a + b*b)

    weighted = [(count * (1 + min(chroma(color), 60) / 12), color) for count, color in pixels]

    def score(key):
        refs = samples[key]
        return sum(weight * min(distance(color, ref) for ref in refs)
                   for weight, color in weighted)

    return min(samples, key=score)


def link_name(path):
    # Equal names from different folders must never overwrite one another.
    name = path.name
    while len(os.fsencode(name)) > 180:
        name = name[1:]
    return hashlib.sha256(os.fsencode(path)).hexdigest()[:12] + "-" + name


# Linux renameat2 with RENAME_NOREPLACE keeps both files even if another
# importer claims the same name between choosing it and moving the picture.
rename = ctypes.CDLL(None, use_errno=True).renameat2
rename.argtypes = [ctypes.c_int, ctypes.c_char_p, ctypes.c_int, ctypes.c_char_p, ctypes.c_uint]


def move_into(path, folder):
    if path.parent == folder:
        return path
    stem = path.stem
    number = 1
    while True:
        suffix = (f" ({number})" if number > 1 else "") + path.suffix
        while len(os.fsencode(stem + suffix)) > 255:
            stem = stem[:-1]
        target = folder / (stem + suffix)
        if rename(-100, os.fsencode(path), -100, os.fsencode(target), 1) == 0:
            return target
        error = ctypes.get_errno()
        if error != errno.EEXIST:
            raise OSError(error, os.strerror(error), str(target))
        number += 1


def signature(path):
    stat = path.stat()
    return [stat.st_mtime_ns, stat.st_ctime_ns, stat.st_ino, stat.st_size]


def sort_library(source, includes=(), assignment=None):
    source = source.expanduser().resolve()
    if source in (Path("/"), Path.home()) or "By Theme" in source.parts:
        raise ValueError("Choose a dedicated wallpaper library")
    source.mkdir(parents=True, exist_ok=True)
    directory = source / "By Theme"
    if directory.is_symlink():
        raise ValueError(f"Theme output is a symbolic link: {directory}")
    directory.mkdir(exist_ok=True)
    schemes = load_schemes()
    groups = {*schemes, "shared"}
    for group in groups:
        folder = directory / group
        if folder.is_symlink():
            raise ValueError(f"Theme folder is a symbolic link: {folder}")
        folder.mkdir(exist_ok=True)
    # An import, a timed scan and a manual assignment can arrive together.
    lock_path = directory / ".sort.lock"
    if lock_path.is_symlink():
        raise ValueError(f"Sort lock is a symbolic link: {lock_path}")
    with lock_path.open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        manifest = directory / ".index.json"
        previous = json.loads(manifest.read_text()) if manifest.exists() else {}
        records = previous.get("files", {})
        if not isinstance(records, dict):
            raise ValueError(f"Invalid wallpaper index: {manifest}")
        version = hashlib.sha256(json.dumps(schemes, sort_keys=True).encode()).hexdigest() + ":lab-3"
        samples = scheme_samples(schemes)
        paths = set()
        for base, dirs, files in os.walk(source, followlinks=False):
            dirs[:] = [name for name in dirs if name != "By Theme" and not name.startswith(".")]
            for name in files:
                path = Path(base) / name
                if (not name.startswith(".") and path.suffix.lower() in EXTENSIONS
                        and not path.is_symlink() and path.is_file()):
                    paths.add(path)
        for group in groups:
            paths.update(path for path in (directory / group).iterdir()
                         if path.suffix.lower() in EXTENSIONS and not path.is_symlink() and path.is_file())
        extra = {Path(path).resolve() for path in includes if Path(path).is_file()}
        extra.update(Path(path) for path, record in records.items()
                     if record.get("extra") and Path(path).is_file())
        assigned_path = None
        if assignment:
            path, group = assignment
            path = path.expanduser().resolve(strict=True)
            if group not in groups or not path.is_file() or path.suffix.lower() not in EXTENSIONS:
                raise ValueError("Choose a wallpaper and a valid theme group")
            extra.add(path)
            assigned_path = path
        # A picture selected outside the library stays where its owner put it.
        paths.update(path for path in extra if not path.is_relative_to(source)
                     and path.suffix.lower() in EXTENSIONS)
        moved = {}
        updated, errors = {}, []
        for path in sorted(paths):
            old = records.get(str(path), {})
            try:
                before = signature(path)
                manual = bool(old.get("manual")) and old.get("group") in groups
                if path == assigned_path:
                    group, manual = assignment[1], True
                elif manual or (previous.get("version") == version and old.get("signature") == before
                                and old.get("group") in groups):
                    group = old["group"]
                else:
                    group = classify(path, samples)
                if path.is_symlink() or signature(path) != before:
                    raise ValueError("Image changed during sorting")
                external = not path.is_relative_to(source)
                target = path if external else move_into(path, directory / group)
                if target != path:
                    moved[str(path)] = str(target)
                updated[str(target)] = {"group": group, "signature": signature(target),
                                        "manual": manual, "extra": external}
            except (OSError, ValueError, Image.DecompressionBombError) as error:
                errors.append(f"{path}: {error}")
                if old:
                    updated[str(path)] = old
        # Retire only links made by the previous version, including saved lock paths.
        for path, record in records.items():
            group = record.get("group")
            if group not in groups:
                continue
            link = directory / group / link_name(Path(path))
            if link.is_symlink() and os.readlink(link) == path:
                target = moved.get(path, path)
                if target in updated:
                    moved[str(link)] = target
                link.unlink()
        current = {"version": version, "files": updated}
        if current != previous:
            atomic_json(manifest, current)
        return {"directory": str(directory), "count": len(updated), "errors": errors, "moved": moved,
                "groups": {path: record["group"] for path, record in updated.items()}}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", required=True, type=Path)
    parser.add_argument("--include", action="append", default=[])
    parser.add_argument("--assign", nargs=2, metavar=("PATH", "THEME"))
    args = parser.parse_args()
    try:
        assignment = (Path(args.assign[0]), args.assign[1]) if args.assign else None
        print(json.dumps(sort_library(args.source, args.include, assignment)))
    except (OSError, ValueError, KeyError, TypeError) as error:
        parser.exit(1, f"sort-wallpapers: {error}\n")


if __name__ == "__main__":
    main()
