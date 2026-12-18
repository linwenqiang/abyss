import contextlib
import io
from pathlib import Path
import tempfile
import unittest

from read_feedback import parse, report


def sample(seq=42, flags="201210", note="window=1280x720"):
    keys = ["bottom", "pan", "marker", "wall", "core", "restart"]
    lines = [f"ABYSS0321 {seq} {flags}"]
    for i, key in enumerate(keys, 1):
        detail = note if flags[i - 1] == "2" else "-"
        lines.append(f"{i} {key} {detail}")
    lines.append(f"END {seq}\n")
    return "\n".join(lines).encode()


class FeedbackTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(dir=Path(__file__).parent)
        self.addCleanup(tmp.cleanup)
        self.directory = Path(tmp.name)
        self.a = self.directory / "abyss_checklist_0321_1.txt"
        self.b = self.directory / "abyss_checklist_0321_2.txt"

    def read(self, expected=0):
        def snapshot():
            return {p.name: p.read_bytes() for p in self.directory.iterdir()}
        before = snapshot()
        with contextlib.redirect_stdout(io.StringIO()) as out:
            self.assertEqual(report(self.directory), expected)
        self.assertEqual(before, snapshot())
        return out.getvalue()

    def test_no_record_or_old_version(self):
        (self.directory / "abyss_checklist_032.txt").write_bytes(b"111111")
        out = self.read()
        self.assertIn("尚未反馈", out)
        self.assertIn("待测项（6）", out)

    def test_latest_by_number_and_grouping(self):
        self.b.write_bytes(sample(10))
        self.a.write_bytes(sample(9, "111111"))
        out = self.read()
        failed, others = out.split("待测项（2）")
        pending, passed = others.split("通过项（2）")
        self.assertIn("未通过项（2）", failed)
        self.assertIn("下沿与窗口", failed)
        self.assertIn("藤木墙", failed)
        self.assertEqual(failed.count("window=1280x720"), 2)
        self.assertIn("镜头推边", pending)
        self.assertIn("重开", pending)
        self.assertIn("移动落点", passed)
        self.assertIn("治疗核心", passed)
        self.a.write_bytes(sample(11, "111111"))
        self.assertIn("通过项（6）", self.read())

    def test_partial_write(self):
        self.b.write_bytes(sample(45, "111111")[:-1])
        self.assertIn("没有有效记录", self.read(1))
        self.a.write_bytes(sample())
        out = self.read()
        self.assertIn("已忽略", out)
        self.assertIn("序号 42", out)
        self.assertNotIn("通过项（6）", out)

    def test_tied_sequences(self):
        self.a.write_bytes(sample())
        self.b.write_bytes(sample())
        self.assertIn("序号 42", self.read())
        self.b.write_bytes(sample(flags="111111"))
        self.assertIn("冲突", self.read(1))

    def test_boundaries(self):
        self.a.write_bytes(sample(1))
        self.b.write_bytes(sample(999999999, "222222", " " + "~" * 799))
        self.assertIn("未通过项（6）", self.read())
        self.b.write_bytes(b"x" * 10000)
        self.assertIn("序号 1", self.read())

    def test_diagnostic_bytes(self):
        raw = sample(note="x@")
        for byte in range(256):
            with self.subTest(byte=byte):
                data = raw.replace(b"@", bytes([byte]))
                if 32 <= byte <= 126:
                    self.assertEqual(parse(data)[2][0], "x" + chr(byte))
                else:
                    with self.assertRaises(ValueError):
                        parse(data)

    def test_malformed(self):
        raw = sample()
        for bad in [
            sample(0), sample("01"), sample(1000000000), sample(-1),
            sample(flags="111113"), sample(flags="0000000"),
            raw.replace(b"0321", b"0320"), raw.replace(b"END 42", b"END 41"),
            raw.replace(b"2 pan", b"2 core"), raw.replace(b"6 restart", b"5 restart"),
            raw.replace(b"2 pan -", b"2 pan extra"), raw.replace(b"3 marker -", b"3 marker "),
            raw.replace(b"\n", b"\r\n"), raw + b"\n", raw[:-1], b"",
            raw.replace(b"1280", b"\xff"), sample(note="x" * 801), sample(note="测"),
            sample(note="-"), sample(note=""), sample(note="   "), sample(note=" -  "),
            sample(note="x\x1b[2J"), sample(note="x\x00"), sample(note="x\ny"),
        ]:
            with self.subTest(raw=bad[:55]), self.assertRaises(ValueError):
                parse(bad)


if __name__ == "__main__":
    unittest.main()
