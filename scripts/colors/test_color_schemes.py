#!/usr/bin/env python3
"""Behaviour and file-safety checks for preset colours and wallpaper groups."""
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

from PIL import Image
from presets import CATALOG, load_schemes, palette
from sort_wallpapers import classify, link_name, scheme_samples, sort_library


class ColorSchemesTest(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.library = self.root / "Wallpapers #1"
        self.library.mkdir()
        self.schemes = load_schemes()

    def image(self, theme="gruvbox-dark", name="wall.png", parent=None):
        path = (parent or self.library) / name
        path.parent.mkdir(parents=True, exist_ok=True)
        image = Image.new("RGB", (120, 80))
        colors = self.schemes[theme]["colors"]
        for i, token in enumerate(("background", "primary", "secondary", "tertiary", "success", "foreground")):
            image.paste(colors[token], (i*20, 0, (i+1)*20, 80))
        image.save(path)
        return path

    def test_every_shell_role_and_terminal_color_is_defined(self):
        appearance = (CATALOG.parent.parent / "modules/common/Appearance.qml").read_text()
        roles = set(re.findall(r"property color m3(\w+):", appearance))
        normalize = lambda key: re.sub(r"(?<!^)(?=[A-Z])", "_", key).lower()
        for scheme in self.schemes.values():
            colors = palette(scheme)
            self.assertTrue({normalize(role) for role in roles}.issubset(colors))
            self.assertEqual([colors[f"term{i}"] for i in range(16)], scheme["terminal"])
            self.assertEqual(colors["terminal_background"], scheme["colors"]["background"])
            self.assertEqual(colors["primary"], scheme["colors"]["primary"])

    def test_palette_needs_no_wallpaper_and_invalid_theme_preserves_last_palette(self):
        output = self.root / "colors.json"
        script = Path(__file__).with_name("presets.py")
        command = [sys.executable, str(script), "--output", str(output), "--theme"]
        subprocess.run([*command, "tokyo-night"], check=True)
        previous = output.read_bytes()
        self.assertEqual(previous, output.with_name("colors-lock.json").read_bytes())
        result = subprocess.run([*command, "../../unknown"], capture_output=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(output.read_bytes(), previous)

    def test_reference_wallpapers_match_and_gray_matches_zenbones(self):
        samples = scheme_samples(self.schemes)
        for theme in self.schemes:
            self.assertEqual(classify(self.image(theme, f"{theme}.png"), samples), theme)
        gray = self.library / "gray.png"
        Image.new("RGB", (50, 50), "gray").save(gray)
        self.assertEqual(classify(gray, samples), "zenbones")

    def test_neutral_background_does_not_hide_a_theme_accent(self):
        path = self.library / "muted.png"
        image = Image.new("RGB", (96, 96), "#32302f")
        image.paste("#ebdbb2", (0, 0, 96, 10))
        image.save(path)
        self.assertEqual(classify(path, scheme_samples(self.schemes)), "gruvbox-dark")

    def test_migrate_old_links_and_cache_real_files(self):
        original = self.image()
        data = original.read_bytes()
        folder = self.library / "By Theme/gruvbox-dark"
        folder.mkdir(parents=True)
        link = folder / link_name(original)
        link.symlink_to(original)
        (folder.parent / ".index.json").write_text(json.dumps({
            "files": {str(original): {"group": "gruvbox-dark"}}}))
        result = sort_library(self.library)
        target = folder / original.name
        self.assertEqual(result["moved"], {str(original): str(target), str(link): str(target)})
        self.assertFalse(link.is_symlink())
        self.assertFalse(original.exists())
        self.assertFalse(target.is_symlink())
        self.assertEqual(target.read_bytes(), data)
        with patch("sort_wallpapers.classify", side_effect=AssertionError("decoded again")):
            self.assertEqual(sort_library(self.library)["count"], 1)

    def test_reclassification_and_manual_moves(self):
        original = self.image(name="wall.bmp")
        target = Path(sort_library(self.library)["moved"][str(original)])
        stat = target.stat()
        self.image("tokyo-night", target.name, target.parent)
        os.utime(target, ns=(stat.st_atime_ns, stat.st_mtime_ns))
        new = Path(sort_library(self.library)["moved"][str(target)])
        self.assertEqual(new.parent.name, "tokyo-night")
        result = sort_library(self.library, assignment=(new, "catppuccin-mocha"))
        manual = Path(result["moved"][str(new)])
        self.image("gruvbox-dark", manual.name, manual.parent)
        self.assertEqual(sort_library(self.library)["groups"], {str(manual): "catppuccin-mocha"})

    def test_duplicate_names_external_import_and_deletion(self):
        first = self.image(parent=self.library / "a")
        second = self.image(parent=self.library / "b")
        external = self.image(parent=self.root / "Downloads")
        (self.library / "outside.png").symlink_to(external)
        result = sort_library(self.library, includes=[external])
        folder = self.library / "By Theme/gruvbox-dark"
        self.assertEqual(set(folder.iterdir()), {folder / "wall.png", folder / "wall (2).png"})
        self.assertTrue(external.is_file())
        self.assertFalse(first.exists() or second.exists())
        (folder / "wall.png").unlink()
        self.assertEqual(sort_library(self.library)["count"], 2)

    def test_existing_file_is_never_overwritten(self):
        original = self.image()
        folder = self.library / "By Theme/gruvbox-dark"
        folder.mkdir(parents=True)
        conflict = folder / original.name
        conflict.write_text("Keep this file")
        result = sort_library(self.library)
        self.assertEqual(conflict.read_text(), "Keep this file")
        self.assertEqual(Path(result["moved"][str(original)]).name, "wall (2).png")

    def test_output_symlink_is_rejected_without_writing_to_its_target(self):
        outside = self.root / "Other files"
        outside.mkdir()
        (self.library / "By Theme").symlink_to(outside, target_is_directory=True)
        with self.assertRaises(ValueError):
            sort_library(self.library)
        self.assertEqual(list(outside.iterdir()), [])

    def test_corrupt_image_does_not_block_other_wallpapers(self):
        self.image()
        (self.library / "broken.png").write_bytes(b"not an image")
        result = sort_library(self.library)
        self.assertEqual(result["count"], 1)
        self.assertEqual(len(result["errors"]), 1)

    def test_bad_manifest_is_preserved(self):
        directory = self.library / "By Theme"
        directory.mkdir()
        manifest = directory / ".index.json"
        manifest.write_text("broken index")
        with self.assertRaises(ValueError):
            sort_library(self.library)
        self.assertEqual(manifest.read_text(), "broken index")

    def test_long_unicode_filename_is_preserved(self):
        original = self.image(name="色" * 80 + ".png")
        result = sort_library(self.library)
        self.assertEqual(result["errors"], [])
        self.assertTrue((self.library / "By Theme/gruvbox-dark" / original.name).is_file())

    def test_exports_use_preset_roles_and_exact_terminal_ground(self):
        config = self.root / "config"
        (config / "kit").mkdir(parents=True)
        (config / "kit/config.json").write_text(json.dumps({
            "appearance": {"palette": {"preset": "catppuccin-mocha"}},
            "background": {"wallpaperPath": str(self.image())}}))
        commands = self.root / "commands"
        commands.mkdir()
        # Keep the test's application theme files in its sandbox and avoid signalling real apps.
        for command in ("gsettings", "pkill", "plasma-apply-colorscheme", "kwriteconfig6", "kwriteconfig5"):
            stub = commands / command
            stub.write_text("#!/bin/sh\nexit 0\n")
            stub.chmod(0o755)
        env = dict(os.environ, XDG_CONFIG_HOME=str(config), XDG_DATA_HOME=str(self.root / "data"),
                   XDG_STATE_HOME=str(self.root / "state"), PATH=f"{commands}:{os.environ['PATH']}")
        switch = Path(__file__).with_name("switchwall.sh")
        gtk = config / "gtk-4.0"
        gtk.mkdir()
        (gtk / "dark.css").write_text("/* original */")
        (gtk / "gtk.css").symlink_to("dark.css")
        (gtk / "gtk-before-kit.css").symlink_to("dark.css")
        gtk3 = config / "gtk-3.0"
        gtk3.mkdir()
        (gtk3 / "gtk-before-kit.css").write_text("/* older */")
        (gtk3 / "gtk.css").write_text("/* newer */")
        subprocess.run(["bash", str(switch), "--theme", "tokyo-night"], env=env, capture_output=True, check=True)
        subprocess.run(["bash", str(switch)], env=env, capture_output=True, check=True)
        self.assertEqual((gtk / "dark.css").read_text(), "/* original */")
        self.assertTrue((gtk / "gtk-before-kit.css").is_symlink())
        self.assertIn('url("gtk-before-kit.css")', (gtk / "gtk.css").read_text())
        self.assertEqual((gtk / "gtk.css").read_text().count("kit-palette.css"), 1)
        self.assertEqual((gtk3 / "gtk-before-kit.css").read_text(), "/* older */")
        self.assertEqual((gtk3 / "gtk-before-kit-1.css").read_text(), "/* newer */")
        self.assertIn('url("gtk-before-kit-1.css")', (gtk3 / "gtk.css").read_text())
        self.assertTrue((self.root / "data/color-schemes/Kit-Wallpaper.colors").is_file())
        kitty = (config / "kitty/kit-wallpaper.conf").read_text()
        self.assertIn("background            #1e1e2e", kitty)
        self.assertIn("foreground            #cdd6f4", kitty)
        self.assertIn("color0  #45475a", kitty)
        self.assertIn('primary = "#89b4fa"', (config / "nordend/colors.toml").read_text())
        self.assertIn("@define-color window_fg_color #cdd6f4;", (config / "gtk-4.0/kit-palette.css").read_text())
        self.assertTrue((self.root / "state/quickshell/kit/user/generated/seethrough.json").is_file())


if __name__ == "__main__":
    unittest.main()
