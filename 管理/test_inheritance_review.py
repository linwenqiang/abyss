"""Run historical failures and authorised exceptions without calling a drawing service."""
import json
import unittest
from pathlib import Path

from 出图前检查 import compile_prompt

HERE = Path(__file__).resolve().parent


class InheritanceTest(unittest.TestCase):
    def plan(self, instruction="延续原稿，只调整侧路。"):
        plan = json.loads((HERE / "雨隙继承.json").read_text(encoding="utf-8-sig"))
        plan["指令"] = instruction
        return plan

    def test_noon_and_small_builders(self):
        for phrase, key in [("将时间设为正午", "光照"), ("set at midday", "光照"),
                            ("主角高度占全图的百分之六", "单位尺度"),
                            ("建筑者约为全屏高度的６％", "单位尺度"),
                            ("heroes at 6% of image height", "单位尺度"),
                            ("缩小角色", "单位尺度")]:
            with self.subTest(phrase=phrase), self.assertRaisesRegex(ValueError, key):
                compile_prompt(self.plan(phrase))

    def test_negated_change_and_unrelated_parameters(self):
        for phrase in ("保持雨夜，禁止改成白昼", "Do not switch to daylight.",
                       "不要缩小人物，沿用第四版", "人物占屏约10%，按钮宽度6%",
                       "保留雨夜，侧路宽度为全图的百分之六"):
            with self.subTest(phrase=phrase):
                self.assertIn(phrase, compile_prompt(self.plan(phrase)))

    def test_mixed_positive_and_negative(self):
        for phrase in ("禁止改成白昼，但把时间设为正午", "不要缩小人物。主角高度占6%",
                       "保持雨夜，不改成白昼，改成白天", "Do not change HUD. Switch to daylight."):
            with self.subTest(phrase=phrase), self.assertRaises(ValueError):
                compile_prompt(self.plan(phrase))

    def test_removed_protection_and_explicit_experiment(self):
        plan = self.plan("改成白昼，仅供独立对照")
        del plan["继承"]["光照"]
        with self.assertRaisesRegex(ValueError, "光照"):
            compile_prompt(plan)
        plan["修改"]["光照"] = "单独的改选实验"
        self.assertIn("白昼", compile_prompt(plan))
        plan["指令"] += "，缩小人物"
        with self.assertRaisesRegex(ValueError, "单位尺度"):
            compile_prompt(plan)

    def test_same_brief_different_sent_text(self):
        plan = self.plan()
        checked = compile_prompt(plan)
        self.assertEqual(checked, compile_prompt(plan, actual=checked))
        with self.assertRaisesRegex(ValueError, "实际指令"):
            compile_prompt(plan, actual=checked + "\n另外加一栋建筑")

    def test_no_blanket_exemption(self):
        plan = self.plan("延续雨夜")
        plan["修改"]["空间布局"] = "把画面改为正午"
        with self.assertRaisesRegex(ValueError, "光照"):
            compile_prompt(plan)
        plan = self.plan()
        plan["继承"]["光照"] = ["任意", "随便"]
        with self.assertRaisesRegex(ValueError, "光照"):
            compile_prompt(plan)


    def test_older_copy_inherits_new_checks(self):
        plan = self.plan()
        plan["继承"]["光照"] = plan["继承"]["光照"][:2]
        self.assertIn("雨夜", compile_prompt(plan))
        plan["指令"] = "改为正午"
        with self.assertRaisesRegex(ValueError, "光照"):
            compile_prompt(plan)


if __name__ == "__main__":
    unittest.main()
