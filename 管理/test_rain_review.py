"""同机位生态回归。历史图不入 Git，缺少时单列跳过。"""
import json
import tempfile
import unittest
from pathlib import Path
from PIL import Image
from 出图前检查 import compile_prompt, rain_master
from 整屏送审 import check, read_frame
from 雨隙同机位 import positions, LOCKS, restore, check_outside

ART = Path(__file__).resolve().parents[1] / "outputs/美术"
ROOT = ART / "地形探索"
LATEST = ROOT / "守口同机位-中层生态02"
MASTER = ART / "V0.2/雨隙守口-01/雨隙守口.png"


class FixedLayer(unittest.TestCase):
    def test_outside(self):
        a = Image.new("RGBA", (1672, 941))
        b = a.copy()
        b.putpixel((30, 37), (1, 2, 3, 255))
        check_outside(a, b)
        b.putpixel((620, 800), (1, 2, 3, 255))
        with self.assertRaisesRegex(ValueError, "固定区外"):
            check_outside(a, b)


@unittest.skipUnless(MASTER.exists() and LATEST.exists(), "需要本地雨隙历史样本")
class RainHistory(unittest.TestCase):
    def setUp(self):
        self.plan = json.loads((LATEST / "02-洄游荧河.json").read_text("utf-8-sig"))
        self.base = read_frame(rain_master())

    def test_source_and_free_exploration(self):
        compile_prompt(self.plan, rain_eco=True)
        self.plan["原稿"] = str(ROOT / "雨隙三种生态-02/01-风蚀盐脊.png")
        self.plan["继承"]["单位尺度"][0] = "人物占屏照旧"
        with self.assertRaisesRegex(ValueError, "直接引用"):
            compile_prompt(self.plan)
        self.plan["修改"]["机位"] = "独立探索新构图"
        del self.plan["继承"]["机位"]
        compile_prompt(self.plan)
        with self.assertRaisesRegex(ValueError, "直接引用"):
            compile_prompt(self.plan, rain_eco=True)

    def test_old_compositions(self):
        for group in ("雨隙三种生态-01", "雨隙三种生态-02"):
            files = list((ROOT/group).glob("*.png"))
            self.assertEqual(len(files), 3)
            for f in files:
                with self.subTest(f=f), self.assertRaisesRegex(ValueError, "战场位置"):
                    positions(self.base, read_frame(f))

    def test_visible_and_exact_size(self):
        transparent = self.base.copy()
        transparent.putpixel((638, 423), (0, 0, 0, 0))
        with self.assertRaisesRegex(ValueError, "不透明"):
            positions(self.base, transparent)
        with self.assertRaisesRegex(ValueError, "1671"):
            read_frame(LATEST / "01-卷叶育光滩.png")

    def test_three_repairs(self):
        for f in (LATEST/"02-洄游荧河.png", LATEST/"03-潮痕呼吸岩.png",
                  ROOT/"守口同机位-琥珀根林01/琥珀根林.png"):
            with self.subTest(f=f), tempfile.TemporaryDirectory(dir=ROOT) as tmp:
                original = read_frame(f)
                positions(self.base, original)
                with self.assertRaisesRegex(ValueError, "固定区"):
                    check(f, MASTER, LOCKS)
                target = Path(tmp)/"checked.png"
                restore(MASTER, f, target)
                check(target, MASTER, LOCKS)
                positions(self.base, read_frame(target))
                check_outside(original, read_frame(target))
                with self.assertRaisesRegex(ValueError, "新的"):
                    restore(MASTER, f, target)
