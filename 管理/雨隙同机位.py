"""仅用于《雨隙守口》环境变体。坐标以 1672×941 定稿左上角为原点。"""
from pathlib import Path
import json
import subprocess
import tempfile
import shutil

# 六个屏幕固定区、四名角色编号与状态条。塔和命中点只做位置诊断。
HUD = {
    "头像": [(9, 9, 82, 88)],
    "潮汐条": [(616, 0, 440, 13), (620, 13, 432, 13), (624, 26, 424, 11), (632, 37, 408, 5)],
    "设置": [(1625, 13, 33, 34)],
    "小地图": [(7, 737, 199, 199)],
    "底栏": [(514, 797, 54, 16), (1170, 800, 35, 13),
             (468, 813, 738, 128), (458, 832, 10, 109), (450, 850, 8, 91),
             (444, 878, 6, 63), (438, 916, 6, 25), (1206, 827, 9, 114),
             (1215, 847, 7, 94), (1222, 874, 7, 67), (1229, 912, 6, 29)],
    "建造栏": [(1266, 727, 399, 210)],
    "玩家1": [(674, 493, 21, 20), (695, 496, 100, 14)],
    "玩家2": [(789, 328, 21, 20), (810, 331, 100, 14)],
    "玩家3": [(899, 470, 21, 20), (920, 473, 101, 14)],
    "玩家4": [(455, 400, 21, 20), (476, 403, 100, 14)],
}
LOCKS = tuple(rect for group in HUD.values() for rect in group)
POINTS = {"左塔": (638, 423), "右塔": (1090, 435), "建筑者": (718, 571),
          "蓝甲": (836, 459), "左命中": (760, 290), "右命中": (959, 290)}


def positions(master, candidate):
    try:
        import cv2
        import numpy as np
    except ImportError as exc:
        raise ValueError("同机位检查需要 NumPy 与 OpenCV") from exc
    if candidate.convert("RGBA").getchannel("A").getextrema() != (255, 255):
        raise ValueError("雨隙同机位候选须为不透明整屏，不能以透明层隐藏战场")
    a, b = (np.asarray(frame.convert("L")) for frame in (master, candidate))
    errors, results = [], []
    for name, (x, y) in POINTS.items():
        patch = a[y-40:y+40, x-40:x+40]
        region = b[y-64:y+64, x-64:x+64]
        scores = cv2.matchTemplate(region, patch, cv2.TM_CCOEFF_NORMED)
        _, score, _, (i, j) = cv2.minMaxLoc(scores)
        dx, dy = i-24, j-24
        report = f"{name} {score:.3f} ({dx:+d},{dy:+d})"
        results.append(report)
        if score < .80 or max(abs(dx), abs(dy)) > 2:
            errors.append(report)
    if errors:
        raise ValueError("战场位置待复核，请对照定稿检查构图或局部重绘，勿直接覆盖界面。"
                         + "，".join(errors))
    return results


def check_outside(before, after):
    import numpy as np
    changed = np.any(np.asarray(before) != np.asarray(after), axis=2)
    for x, y, w, h in LOCKS:
        changed[y:y+h, x:x+w] = False
    if changed.any():
        raise ValueError(f"固定区外有 {changed.sum()} 个像素被改动，请检查分层边界")


def restore(master, source, target):
    from 整屏送审 import check, read_frame
    if target.suffix.lower() != ".png" or target.exists():
        raise ValueError("固定层输出须为新的 .png 文件，保留原始候选")
    script = Path(__file__).with_name("雨隙固定层.ps1")
    with tempfile.TemporaryDirectory(dir=target.parent) as tmp:
        draft = Path(tmp) / "review.png"
        subprocess.run(["pwsh", "-NoProfile", "-NonInteractive", "-File", str(script),
                        str(master.resolve()), str(source.resolve()), str(draft),
                        json.dumps(LOCKS)], check=True)
        check(draft, master, LOCKS)
        check_outside(read_frame(source), read_frame(draft))
        with draft.open("rb") as src, target.open("xb") as dest:
            shutil.copyfileobj(src, dest)
