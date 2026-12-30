#!/usr/bin/env python3
"""Check the filesystem events that should trigger automatic wallpaper sorting."""
from pathlib import Path
import tempfile
import unittest

from watch_wallpapers import WallpaperWatch


class WallpaperWatchTest(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.source = Path(self.temporary.name) / "Wallpapers #1"
        self.watch = WallpaperWatch(self.source)
        self.addCleanup(self.watch.close)

    def test_copy_waits_for_writer_to_close(self):
        with (self.source / "photo.png").open("wb") as stream:
            stream.write(b"first part")
            stream.flush()
            self.assertFalse(self.watch.changed(0.05))
            stream.write(b"last part")
        self.assertTrue(self.watch.changed(1))

    def test_temporary_download_is_only_seen_when_renamed(self):
        temporary = self.source / "photo.png.part"
        temporary.write_bytes(b"download")
        self.assertFalse(self.watch.changed(0.05))
        temporary.rename(self.source / "photo.png")
        self.assertTrue(self.watch.changed(1))

    def test_new_subfolder_is_watched(self):
        folder = self.source / "New pictures"
        folder.mkdir()
        self.assertTrue(self.watch.changed(1))
        (folder / "photo.JPG").write_bytes(b"new image")
        self.assertTrue(self.watch.changed(1))

    def test_populated_directory_moved_into_library_is_seen(self):
        folder = self.source.parent / "Incoming"
        folder.mkdir()
        (folder / "photo.webp").write_bytes(b"new image")
        self.assertFalse(self.watch.changed(0.05))
        folder.rename(self.source / "Imported")
        self.assertTrue(self.watch.changed(1))
        (self.source / "Imported/photo.webp").write_bytes(b"replaced")
        self.assertTrue(self.watch.changed(1))

    def test_generated_theme_folders_do_not_trigger_sort_loops(self):
        folder = self.source / "By Theme"
        folder.mkdir()
        self.assertFalse(self.watch.changed(0.05))
        (folder / "gruvbox-dark").mkdir()
        (folder / "gruvbox-dark/link.png").symlink_to(self.source / "image.png")
        self.assertFalse(self.watch.changed(0.05))

    def test_overwrite_rename_and_delete_are_seen(self):
        path = self.source / "photo.png"
        path.write_bytes(b"image")
        self.assertTrue(self.watch.changed(1))
        path.write_bytes(b"other")
        self.assertTrue(self.watch.changed(1))
        path = path.rename(self.source / "renamed.png")
        self.assertTrue(self.watch.changed(1))
        path.unlink()
        self.assertTrue(self.watch.changed(1))

    def test_library_replacement_is_watched(self):
        self.source.rename(self.source.parent / "Old wallpapers")
        self.assertTrue(self.watch.changed(1))
        self.source.mkdir()
        self.assertTrue(self.watch.changed(1))
        (self.source / "photo.avif").write_bytes(b"new image")
        self.assertTrue(self.watch.changed(1))

    def test_symlink_arrival_is_seen_without_a_writer(self):
        target = self.source.parent / "photo.png"
        target.write_bytes(b"image")
        self.assertFalse(self.watch.changed(0.05))
        (self.source / "photo.png").symlink_to(target)
        self.assertTrue(self.watch.changed(1))

    def test_unrelated_files_are_ignored(self):
        (self.source / "notes.txt").write_text("notes")
        self.assertFalse(self.watch.changed(0.05))


if __name__ == "__main__":
    unittest.main()
