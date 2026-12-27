import unittest
from pathlib import Path
from tempfile import TemporaryDirectory

from PIL import Image
from 整屏送审 import check, comparison


class ReviewTest(unittest.TestCase):
    def setUp(self):
        folder = TemporaryDirectory(dir=Path(__file__).resolve().parent)
        self.addCleanup(folder.cleanup)
        self.base = Path(folder.name) / "基准.png"
        self.image = Path(folder.name) / "送审.png"
        self.frame = Image.new("RGBA", (1672, 941), "black")
        self.frame.save(self.base)

    def test_wrong_width(self):
        Image.new("RGB", (1671, 941)).save(self.image)
        with self.assertRaisesRegex(ValueError, "1671×941"):
            check(self.image)

    def test_side_by_side(self):
        self.frame.putpixel((10, 10), (255, 0, 0, 255))
        self.frame.save(self.image)
        out = self.base.parent / "对照.html"
        check(self.image, self.base, [(0, 0, 8, 8)])
        comparison(self.base, self.image, out, "尺寸和指定固定区")
        html = out.read_text("utf-8")
        self.assertLess(html.index(self.base.as_uri()), html.index(self.image.as_uri()))
        self.assertIn("待人工复核", html)
        with self.assertRaisesRegex(ValueError, "同一文件"):
            comparison(self.image, self.image, out, "仅尺寸")
        with self.assertRaisesRegex(ValueError, "有变化"):
            check(self.image, self.base, [(10, 10, 1, 1)])

    def test_fixed_area(self):
        self.frame.putpixel((100, 200), (255, 0, 0, 255))
        self.frame.save(self.image)
        check(self.image, self.base, [(0, 0, 100, 941)])
        for regions in ([], [(0, 0, 1, 1), (100, 200, 1, 1)]):
            with self.assertRaisesRegex(ValueError, "有变化"):
                check(self.image, self.base, regions)

    def test_inputs(self):
        self.frame.save(self.image)
        check(self.image, self.base)
        for baseline, regions in [(None, [(0, 0, 1, 1)]), (self.image, []),
                                  (self.base, [(1671, 0, 2, 1)])]:
            with self.assertRaises(ValueError):
                check(self.image, baseline, regions)


if __name__ == "__main__":
    unittest.main()
