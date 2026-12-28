import unittest
from pathlib import Path

from pipeline import load, inspect_plan, Plugin
from checks import POOL


def sample(name):
    return load(Path(__file__).parent / "examples" / (name + ".json"))


class PipelineTests(unittest.TestCase):
    def test_selection(self):
        for name, expected in [
            ("guard", ["collision", "facing", "warning", "clips"]),
            ("burrow", ["warning", "phases"]),
            ("storm", ["warning"]),
        ]:
            report = inspect_plan(sample(name), POOL)
            self.assertEqual(report["selected"], expected)
            self.assertEqual(report["failures"], [])

    def assert_block(self, name, track, field, value, rule):
        plan = sample(name)
        plan["tracks"][track][field] = value
        failures = inspect_plan(plan, POOL)["failures"]
        self.assertEqual([f["plugin"] for f in failures], [rule])
        self.assertIn(track, failures[0]["owners"])

    def test_missing_warning(self):
        self.assert_block("burrow", "feedback", "warning_ms", None, "warning")

    def test_wrong_angle(self):
        self.assert_block("guard", "feedback", "facing_deg", 90, "facing")

    def test_collision(self):
        self.assert_block("guard", "behavior", "collision_radius", 60, "collision")

    def test_phase_missing_cue(self):
        self.assert_block("burrow", "feedback", "phase_cues", ["hidden"], "phases")

    def test_missing_death(self):
        self.assert_block("guard", "form", "clips", ["hit"], "clips")

    def test_invalid_number(self):
        for value in [True, float("nan"), float("inf"), -2, "46"]:
            self.assert_block("guard", "behavior", "collision_radius", value, "collision")

    def test_no_silent_bypass(self):
        for tags in [[], ["typo"], ["solid", "solid"], "solid"]:
            plan = sample("guard")
            plan["intent"]["tags"] = tags
            with self.assertRaises(ValueError):
                inspect_plan(plan, POOL)
        with self.assertRaises(ValueError):
            inspect_plan(sample("storm"), POOL + POOL)

    def test_orphan_criterion(self):
        plan = sample("guard")
        plan["intent"]["tags"].remove("telegraph")
        with self.assertRaisesRegex(ValueError, "warning_min_ms"):
            inspect_plan(plan, POOL)

    def test_other_content_kinds_share_warning(self):
        for kind in ("construct", "meme_skill"):
            plan = sample("storm")
            plan["intent"]["kind"] = kind
            self.assertEqual(inspect_plan(plan, POOL)["selected"], ["warning"])

    def test_defect_replay(self):
        plan = sample("guard")
        plan["tracks"]["feedback"]["recovery_ms"] = 0
        self.assertFalse(inspect_plan(plan, POOL)["failures"])
        recovery = Plugin("recovery", {"wall_attack", "telegraph"}, ("feedback",),
                          lambda c, t: None if t["feedback"]["recovery_ms"] > 0
                          else "missing recovery")
        extended = POOL + (recovery,)
        self.assertEqual(inspect_plan(plan, extended)["failures"][0]["plugin"], "recovery")
        self.assertFalse(inspect_plan(sample("guard"), extended)["failures"])
        self.assertNotIn("recovery", inspect_plan(sample("burrow"), extended)["selected"])
