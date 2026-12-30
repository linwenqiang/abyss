"""Standalone to preserve the historical 13-test Native gate."""
import contextlib
import io
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

import disk_governance as disk
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "v04"))
import private_run as launch


class Governance(unittest.TestCase):
    def setUp(self):
        self.root = Path(self.enterContext(tempfile.TemporaryDirectory())).resolve()
        self.enterContext(patch.object(disk, "ROOT", self.root))
        self.base = next(disk.allowed())
        self.run = self.base / ("p0_" + "a"*32)
        self.run.mkdir(parents=True)
        self.enterContext(patch.object(launch, "PRIVATE", self.base))
        self.enterContext(patch.object(launch, "EVIDENCE", self.root / "outputs/private-evidence"))
        self.enterContext(patch.dict(os.environ, ABYSS_KEEP_PRIVATE="0"))

    def test_allowlist(self):
        for name in ("outputs", ".git", "备份", "docs/research", "bakekujira/work/v04/private",
                     "来自深渊-3D工具与源资产", "other/work/v04/private"):
            self.assertFalse(disk.eligible(self.root / name / self.run.name))
        self.assertFalse(disk.eligible(self.run))
        self.assertFalse(disk.eligible(self.base / "p0_abc"))
        (self.run / "report.html").touch()
        self.assertFalse(disk.measure(self.run)[2])

    def test_dry_run_and_double_confirmation(self):
        with patch.object(disk, "eligible", return_value=True), contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
            disk.main([])
            disk.main(["--dry-run"])
            for args in (["--apply"], ["--confirm"], ["--dry-run", "--apply", "--confirm"]):
                with self.assertRaises(SystemExit):
                    disk.main(args)
            self.assertTrue(self.run.exists())
            disk.main(["--apply", "--confirm"])
            self.assertFalse(self.run.exists())

    def test_failed_capture_exports_and_preserves_neighbor(self):
        with self.assertRaisesRegex(RuntimeError, "capture failed"):
            with launch.private_run() as (folder, dest):
                (folder / "e1.png").write_bytes(b"shot")
                (folder / "game").mkdir()
                (folder / "game/engine.log").write_bytes(b"log")
                (folder / "game/unused.tga").touch()
                raise RuntimeError("capture failed")
        self.assertFalse(folder.exists())
        self.assertTrue(self.run.exists())
        self.assertEqual((dest / "e1.png").read_bytes(), b"shot")
        self.assertEqual((dest / "game/engine.log").read_bytes(), b"log")
        self.assertFalse((dest / "game/unused.tga").exists())

    def test_only_successful_sessions_are_report_inputs(self):
        with launch.private_run() as (folder, dest):
            (folder / "proof.json").write_text("{}")
        here = self.root / "work/v04"
        receipt = launch.subprocess.CompletedProcess([], 0, b"CAPTURE_ID=" + dest.name.encode() + b"\r\n")
        with patch.object(launch.subprocess, "run", return_value=receipt), contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(launch.capture_session("1000231", here), dest)
        self.assertEqual(launch.evidence_path(self.run.name, here), here / "private" / self.run.name)
        with self.assertRaises(ValueError):
            launch.evidence_path("../other", here)
        self.assertEqual(list(launch.captures("p0_*/proof.json")), [dest / "proof.json"])
        self.assertFalse(folder.exists())

    def test_stale_session_needs_exact_release_and_idle_game(self):
        marker = self.base / ".retired-sessions"
        marker.write_text("deadbeef " + self.run.name, encoding="utf8")
        def reply(cmd, **kwargs):
            if cmd[0] == "tasklist.exe":
                return listing
            if "--absolute-git-dir" in cmd:
                return os.fsencode(self.root)
            if "--show-toplevel" in cmd:
                return os.fsencode(self.base.parents[2])
            return b"deadbeef" if "HEAD" in cmd else b""
        listing = b'"System"'
        with patch.object(disk.subprocess, "check_output", side_effect=reply):
            self.assertFalse(disk.eligible(self.run))
            os.utime(self.run, (100, 100))
            self.assertTrue(disk.eligible(self.run))
            lock = self.root / "locked"
            lock.touch()
            self.assertFalse(disk.eligible(self.run))
            lock.unlink()
            listing += b'"Game_x64h.exe"'
            self.assertFalse(disk.eligible(self.run))
            marker.write_text("other " + self.run.name)
            listing = b'"System"'
            self.assertFalse(disk.eligible(self.run))

    def test_keep_and_smoke(self):
        with patch.dict(os.environ, ABYSS_KEEP_PRIVATE="1"):
            with launch.private_run() as (folder, dest):
                self.assertEqual(folder, dest)
        self.assertTrue(folder.exists())
        with launch.private_run(smoke=True) as (other, _):
            self.assertTrue(other.exists())
        self.assertFalse(other.exists())
        self.assertTrue(folder.exists())

    def test_export_error_keeps_original(self):
        with self.assertRaises(OSError), patch.object(launch, "export", side_effect=OSError):
            with launch.private_run() as (folder, _):
                pass
        self.assertTrue(folder.exists())


if __name__ == "__main__":
    unittest.main()
