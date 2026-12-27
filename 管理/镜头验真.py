"""固定战斗姿态的离线镜头检查。世界坐标与 HUD 坐标分开，单位顺序由场景提供。

场景接入示意（在变换全部完成后，读取和复算走不同来源）：

    geometry = capture_geometry(bpy.context, mesh_groups)
    def reference(i):
        lens = planned_camera(i)
        return dict(lens=lens.params, scale=unit_scale,
                    units=[lens.project(*p) for p in anchors],
                    bounds=project_bounds(geometry, lens.project),
                    command=lens.project(*target))
    check_take(frame_count, read_frame_and_metadata, reference, health_bar_rects,
               hud_rects, marker_radius=radius, players=player_indices)

read_frame_and_metadata(i) 应检查第 i 张整屏存在且可读，再返回该帧保存的五项记录。
固定区、血条和投影框均以设计画幅左上角为原点，按左、上、右、下排列。
"""
from itertools import combinations

import numpy as np

from 整屏送审 import SIZE


def capture_geometry(context, groups):
    """缩放和摆姿完成后调用。仅移动镜头可复用快照，改变单位后须重新取数。"""
    context.view_layer.update()
    graph = context.evaluated_depsgraph_get()
    result = []
    for index, group in enumerate(groups):
        parts = []
        for obj in group:
            mesh = obj.evaluated_get(graph)
            points = np.empty((len(mesh.data.vertices), 3), dtype=np.float32)
            mesh.data.vertices.foreach_get("co", points.ravel())
            transform = np.asarray(mesh.matrix_world, dtype=float)
            parts.append(points @ transform[:3, :3].T + transform[:3, 3])
        if not parts or not any(len(p) for p in parts):
            raise ValueError(f"单位 {index} 没有可测量顶点")
        world = np.vstack(parts)
        if not np.isfinite(world).all():
            raise ValueError(f"单位 {index} 顶点坐标无效")
        world.flags.writeable = False
        result.append(world)
    if not result:
        raise ValueError("场景缺少单位")
    return tuple(result)


def project_bounds(geometry, project):
    """project(x,y,z) 接收世界坐标数组，返回设计画幅像素。范围包含被挡住的顶点。"""
    boxes = []
    for points in geometry:
        u, v = project(*points.T)
        boxes.append([float(u.min()), float(v.min()), float(u.max()), float(v.max())])
    _boxes(boxes, "模型投影")
    return boxes


def _boxes(boxes, name):
    a = np.asarray(boxes, dtype=float)
    if (a.ndim != 2 or a.shape[1] != 4 or not len(a) or not np.isfinite(a).all()
            or (a[:, :2] >= a[:, 2:]).any()):
        raise ValueError(f"{name} 需要有效的左、上、右、下像素坐标")
    return a


def _match(actual, expected, field, tolerance):
    a, b = np.asarray(actual, dtype=float), np.asarray(expected, dtype=float)
    if a.shape != b.shape or not a.size or not np.isfinite([a, b]).all():
        raise ValueError(f"{field} 缺项、数量不符或含无效值")
    delta = np.abs(a - b)
    if delta.max() > tolerance:
        at = np.unravel_index(delta.argmax(), delta.shape)
        fix = "请刷新场景并重算投影" if field == "bounds" else "请核对基准和帧序"
        raise ValueError(f"{field}{tuple(map(int, at))} 偏差 {delta.max():.4f}，{fix}")


def _overlap(a, b):
    return bool((a[:2] < b[2:]).all() and (b[:2] < a[2:]).all())


def check_take(count, read, reference, layout, panels, *, marker_radius, players):
    """按计划帧数检查，缺帧即失败。read(i) 返回记录，reference(i) 来自独立的机位及几何。
    layout(record) 返回与单位同序的血条框。panels 为固定遮挡区，players 为需避让的玩家下标。
    机位和比例按 1e-6、投影按 0.1 像素比对，仅用于离线浮点复算。
    """
    if type(count) is not int or count < 1:
        raise ValueError("需要预先声明正整数帧数")
    fixed = _boxes(panels, "界面遮挡区")
    if not np.isfinite(marker_radius) or marker_radius <= 0:
        raise ValueError("请声明移动标记的像素安全半径")
    players = tuple(players)
    if not players or any(type(p) is not int or p < 0 for p in players):
        raise ValueError("请声明玩家下标")
    for i in range(count):
        try:
            record, expected = read(i), reference(i)
            for field in ("lens", "scale", "units", "bounds", "command"):
                _match(record[field], expected[field], field, 1e-6 if field in ("lens", "scale") else .1)
            bounds = _boxes(record["bounds"], "模型投影")
            bars = _boxes(layout(record), "血条")
            if (len(bounds) != len(bars) or np.shape(record["units"]) != (len(bars), 2)
                    or max(players) >= len(bounds)):
                raise ValueError("单位、玩家下标或血条数量不符")
            x, y = np.asarray(record["command"], dtype=float)
            r = marker_radius
            marker = np.array([x-r, y-r, x+r, y+r])
            for name, rect in [("移动落点", marker), *[(f"血条 {j}", b) for j, b in enumerate(bars)]]:
                if (rect[:2] < 0).any() or (rect[2:] > SIZE).any():
                    raise ValueError(f"{name} 超出画幅")
                if any(_overlap(rect, panel) for panel in fixed):
                    raise ValueError(f"{name} 进入界面遮挡区，请核对镜头和安全距离")
            for p in players:
                if any(_overlap(bounds[p], panel) for panel in fixed):
                    raise ValueError(f"玩家 {p} 投影进入界面遮挡区")
            for a, b in combinations(range(len(bars)), 2):
                if _overlap(bars[a], bars[b]):
                    raise ValueError(f"血条 {a} 与 {b} 重叠")
        except (OSError, KeyError, IndexError, ValueError, TypeError) as error:
            raise ValueError(f"第 {i} 帧（从 0 起）检查失败，{error}") from error
    return count
