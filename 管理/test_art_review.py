import json
import unittest
from pathlib import Path

from 出图前检查 import compile_prompt


class ArtReview(unittest.TestCase):
    def setUp(self):
        self.plan = json.loads(Path(__file__).with_name("雨隙继承.json").read_text("utf-8"))
        self.plan["指令"] = "沿用原稿，绘制完整实战整屏。"

    def test_rejected_instructions(self):
        for phrase, key in [("Cool jade daylight from a crack above", "光照"),
                            ("Heroes small about 8-9% of full image height", "单位尺度"),
                            ("No giant flowers or symmetric purple mushroom border", "生态"),
                            ("REDESIGN the entire terrain and composition", "质感")]:
            with self.subTest(phrase=phrase), self.assertRaisesRegex(ValueError, key):
                compile_prompt(dict(self.plan, 指令=phrase))

    def test_check_all_fields(self):
        self.plan["探索"]["构筑"] = "改为白昼"
        with self.assertRaisesRegex(ValueError, "光照"):
            compile_prompt(self.plan)

    def test_scope(self):
        self.plan["修改"]["光照"] = "调亮"
        with self.assertRaisesRegex(ValueError, "光照"):
            compile_prompt(self.plan)

    def test_prompt(self):
        result = compile_prompt(self.plan)
        for part in ("雨夜", "空间布局", "错开塔位", self.plan["指令"]):
            self.assertIn(part, result)
