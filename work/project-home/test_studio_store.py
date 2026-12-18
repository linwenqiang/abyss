"""Run with python -B work/project-home/test_studio_store.py."""
import json
import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from PIL import Image

from studio_store import Store, StoreConflict, _writer


class StoreTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory(dir=Path(__file__).resolve().parent)
        self.addCleanup(folder.cleanup)
        self.base = Path(folder.name)
        self.store = Store(self.base)

    def test_empty_and_legacy_layout(self):
        self.assertEqual(self.store.load(), dict(positions={}, camera=None, objects=[], edges=[], legacy=False))
        self.assertFalse(list(self.base.iterdir()))
        positions = {"now": [0, -75.5], "unknown-project-key": [1, 2]}
        self.store.old.write_text(json.dumps(positions), encoding="utf-8")
        self.assertEqual(self.store.load()["positions"], positions)
        old = json.dumps(dict(positions=positions, camera=[0.95, 528.1, 24])).encode("utf-8-sig")
        self.store.old.write_bytes(old)
        state = self.store.load()
        self.assertTrue(state["legacy"])
        self.assertEqual(state["camera"], [.95, 528.1, 24])
        self.store.save(state)
        self.assertTrue(state["legacy"])
        self.assertEqual(Store(self.base).load(), dict(state, legacy=False))
        self.assertEqual(self.store.old.read_bytes(), old)

    def test_bad_legacy_preserves_valid_positions(self):
        self.store.old.write_text('{"positions":{"now":[1,3],"bad":[true,3]},"camera":[0,1,2]}')
        state = self.store.load()
        self.assertEqual(state["positions"], {"now": [1, 3]})
        self.assertIsNone(state["camera"])
        self.assertTrue(self.store.warning)

    def test_creation_move_refresh_reopen(self):
        state = self.store.load()
        path = self.base / "测试.png"
        Image.new("RGBA", (5000, 100), (1, 2, 3, 128)).save(path)
        rel = self.store.import_image(path)
        self.assertEqual(self.store.import_image(path), rel)
        self.assertEqual(len(list((self.base / "board-images").iterdir())), 1)
        path.rename(self.base / "moved.png")
        state.update(
            positions={"n-abc": [4, 7], "i-xyz": [-50, 123]},
            camera=[.56, 500, -100],
            objects=[dict(key="n-abc", kind="note", color="yellow", text="首波\n想法"),
                     dict(key="i-xyz", kind="image", asset=rel, text="测试", width=450)],
            edges=[["i-xyz", "n-abc"], ["n-abc", "future-card"]],
            extra={"未知字段": 1},
        )
        self.store.save(state)
        state["positions"]["i-xyz"] = [-310.25, 0]
        state["objects"][0]["text"] += "，改动"
        self.store.save(state)
        self.assertEqual(self.store.load(), state)
        restarted = Store(self.base)
        self.assertEqual(restarted.load(), state)
        with Image.open(restarted.image_path(rel)) as im:
            self.assertEqual(max(im.size), 4096)
            self.assertEqual(im.getpixel((0, 0))[3], 128)
        restarted.image_path(rel).unlink()
        with self.assertRaises(OSError):
            restarted.image_path(rel)
        self.assertEqual(restarted.load(), state)

    def test_orientation_and_corrupt_cache_repair(self):
        path = self.base / "photo.jpg"
        exif = Image.Exif()
        exif[274] = 6
        Image.new("RGB", (11, 24)).save(path, exif=exif)
        rel = self.store.import_image(path)
        cached = self.store.image_path(rel)
        with Image.open(cached) as im:
            self.assertEqual(im.size, (24, 11))
            self.assertFalse(im.getexif())
        cached.write_bytes(b"corrupt")
        with self.assertRaises(OSError):
            self.store.image_path(rel)
        self.assertEqual(self.store.import_image(path), rel)
        self.assertEqual(self.store.image_path(rel), cached)

    def test_reject_unsafe_assets_and_large_input(self):
        path = self.base / "test.png"
        path.write_bytes(b"not an image")
        with self.assertRaises(OSError):
            self.store.import_image(path)
        for name in [str(path), "../test.png", "board-images/../test.png",
                     "board-images/test.png", "board-images/" + "0" * 64 + ".png:stream", None]:
            with self.subTest(name=name), self.assertRaises(OSError):
                self.store.image_path(name)
        with patch("studio_store.Image.open") as opened:
            source = opened.return_value.__enter__.return_value
            source.width, source.height = 8000, 8000
            with self.assertRaises(OSError):
                self.store.import_image(path)
            source.thumbnail.assert_not_called()
        self.assertFalse((self.base / "board-images").exists())

    def test_conflicting_writers_and_lock_release(self):
        other = Store(self.base)
        a, b = self.store.load(), other.load()
        with _writer(self.base / "board-studio.lock"), self.assertRaises(StoreConflict):
            self.store.save(a)
        self.store.save(a)
        with self.assertRaises(StoreConflict):
            other.save(b)
        b = other.load()
        a["positions"]["now"] = [8, 8]
        self.store.save(a)
        with self.assertRaises(StoreConflict):
            other.save(b)
        self.assertEqual(other.load(), a)

    def test_recover_first_and_previous_backup(self):
        state = self.store.load()
        state["positions"]["now"] = [1, 2]
        self.store.save(state)
        self.store.file.unlink()
        self.assertEqual(self.store.load(), state)
        self.assertTrue(self.store.warning)
        self.store.save(state)
        self.store.save(dict(state, camera=[1, 2, 3]))
        self.store.file.write_bytes(b"damaged")
        self.assertEqual(self.store.load(), state)
        self.assertTrue(self.store.warning)
        self.store.save(state)
        self.assertEqual(next(self.base.glob("*.broken")).read_bytes(), b"damaged")
        self.assertEqual(self.store.load(), state)
        self.assertFalse(self.store.warning)

    def test_block_blank_overwrite_if_unrecoverable(self):
        self.store.old.write_text('{"now":[1,2]}')
        self.store.file.write_bytes(b'{"positions":{}}')
        self.store.backup.write_bytes(b"invalid")
        state = self.store.load()
        self.assertTrue(self.store.warning)
        with self.assertRaises(OSError):
            self.store.save(state)
        self.assertEqual(self.store.file.read_bytes(), b'{"positions":{}}')
        self.assertEqual(self.store.backup.read_bytes(), b"invalid")

    def test_atomic_failure_does_not_publish_partial_state(self):
        state = self.store.load()
        replace = os.replace

        def fail_main(src, target):
            if target == self.store.file:
                raise OSError("drive full")
            return replace(src, target)

        with patch("studio_store.os.replace", fail_main), self.assertRaises(OSError):
            self.store.save(state)
        self.assertFalse(self.store.backup.exists())
        self.store.save(state)
        with patch("studio_store.os.replace", fail_main), self.assertRaises(OSError):
            self.store.save(dict(state, camera=[1, 2, 3]))
        self.assertEqual(Store(self.base).load(), state)
        self.assertFalse(list(self.base.glob(".studio-*")))
        self.store.save(dict(state, camera=[1, 2, 3]))

    def test_invalid_save_leaves_existing_edits_alone(self):
        state = self.store.load()
        self.store.save(state)
        before = self.store.file.read_bytes()
        for bad in [dict(camera=[float("nan"), 0, 0]), dict(positions={"now": [False, 1]}),
                    dict(edges=[["a", 0]]), dict(objects=[dict(kind="note", key="n-a", text="")]),
                    dict(objects=[dict(kind="image", key="i-a", text="", asset="../test.jpg")],
                         positions={"i-a": [1, 2]})]:
            with self.subTest(bad=bad), self.assertRaises(OSError):
                self.store.save(dict(state, **bad))
            self.assertEqual(self.store.file.read_bytes(), before)


if __name__ == "__main__":
    unittest.main(verbosity=2)
