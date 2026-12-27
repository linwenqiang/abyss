"""用最小场景独立复现缩放过期、缺帧和落点遮挡。无需 Blender 或本地录像。"""
import unittest
from types import SimpleNamespace

import numpy as np

from 镜头验真 import capture_geometry, check_take, project_bounds


class GeometryTest(unittest.TestCase):
    def test_refresh_before_evaluation(self):
        events = []
        matrix = np.diag([1.1, 1.1, 1.1, 1.])
        matrix[:3, 3] = (12, 8, 0)

        def update():
            events.append("update")
            matrix[0, 0] = 1

        def graph():
            events.append("graph")
            return "current"

        class Vertices(list):
            def foreach_get(self, key, out):
                out[:] = np.ravel(self)

        def evaluate(deps):
            events.append(deps)
            vertices = Vertices([(0, 0, 0), (20, 20, 1)])
            return SimpleNamespace(data=SimpleNamespace(vertices=vertices), matrix_world=matrix)

        ctx = SimpleNamespace(view_layer=SimpleNamespace(update=update), evaluated_depsgraph_get=graph)
        obj = SimpleNamespace(evaluated_get=evaluate)
        geometry = capture_geometry(ctx, [[obj]])
        self.assertEqual(events, ["update", "graph", "current"])
        matrix[0, 0] = 5
        self.assertEqual(project_bounds(geometry, lambda x, y, z: (x, y)), [[12, 8, 32, 30]])
        self.assertFalse(geometry[0].flags.writeable)
        for empty in ([], [[]]):
            with self.assertRaises(ValueError):
                capture_geometry(ctx, empty)


def frame(i):
    return dict(lens=[i, 0, 4200, 60, .96], scale=1/1.1, units=[[500+i, 400], [700+i, 350]],
                bounds=[[470+i, 305.92, 530+i, 400], [675+i, 290, 725+i, 350]],
                command=[800+i, 765.84])


class TakeTest(unittest.TestCase):
    def verify(self, read=frame, reference=frame, bars=None):
        def layout(record):
            return bars if bars is not None else [
                [l, t-18, r, t-8] for l, t, r, b in record["bounds"]]

        return check_take(3, read, reference, layout, [[436, 799, 1236, 941]],
                          marker_radius=26, players=[0])

    def test_complete(self):
        self.assertEqual(self.verify(), 3)

    def test_missing_middle_frame(self):
        with self.assertRaisesRegex(ValueError, "第 1 帧"):
            self.verify({0: frame(0), 2: frame(2)}.__getitem__)

    def test_stale_geometry_and_shifted_inputs(self):
        bad = frame(1)
        bad["bounds"][0][1] = 400 - 104.59
        for field, value in [("bounds", bad["bounds"]), ("units", [[500, 400]]),
                             ("command", [850, float("nan")]), ("lens", frame(0)["lens"]),
                             ("scale", 1)]:
            with self.subTest(field=field), self.assertRaisesRegex(ValueError, "第 1 帧.*" + field):
                self.verify(lambda i: {**frame(i), field: value} if i == 1 else frame(i))

    def test_marker_overlap_even_if_center_clear(self):
        for y in (811.46, 774):
            def moving(i):
                return dict(frame(i), command=[800, y]) if i == 1 else frame(i)
            with self.assertRaisesRegex(ValueError, "第 1 帧.*移动落点"):
                self.verify(moving, moving)

    def test_bars_and_player(self):
        first = [470, 280, 530, 290]
        for box, reason in [(first, "重叠"), ([600, 790, 700, 810], "遮挡区"),
                            ([600, -1, 700, 8], "超出画幅")]:
            with self.assertRaisesRegex(ValueError, reason):
                self.verify(bars=[first, box])

        def crowded(i):
            record = frame(i)
            record["bounds"][0][3] = 805
            return record

        with self.assertRaisesRegex(ValueError, "玩家 0"):
            self.verify(crowded, crowded)


if __name__ == "__main__":
    unittest.main()
