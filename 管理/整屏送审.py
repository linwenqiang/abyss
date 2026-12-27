"""设计整屏专用入口。参考图、局部裁切和原生实机截图仍用看图预览。"""
import argparse
import subprocess
from html import escape
from pathlib import Path

from PIL import Image, ImageChops

from 看图预览 import build_html, launch_windowed

SIZE = (1672, 941)


def read_frame(path):
    with Image.open(path) as image:
        if image.size != SIZE:
            raise ValueError(f"{path.name} 为 {image.width}×{image.height}，需要 1672×941。"
                             "请核对原始画布，禁止拉伸或裁切补齐。")
        if image.getexif().get(274, 1) != 1 or getattr(image, "is_animated", False):
            raise ValueError("请使用方向已归一的静态整屏图")
        return image.convert("RGBA")


def check(path, baseline=None, regions=()):
    frame = read_frame(path)
    if not baseline:
        if regions:
            raise ValueError("指定固定区时需要 --base 基准图")
        return
    if path.samefile(baseline):
        raise ValueError("基准与候选指向同一文件，请保留独立的原稿")
    original = read_frame(baseline)
    for region in regions or [(0, 0, *SIZE)]:
        x, y, w, h = region
        if not (0 <= x < x+w <= frame.width and 0 <= y < y+h <= frame.height):
            raise ValueError(f"固定区 {region} 越界或为空，请使用左上角 x y 宽 高")
        box = x, y, x+w, y+h
        delta = ImageChops.difference(frame.crop(box), original.crop(box))
        # RGBA 默认只看 alpha，逐通道检查才能发现不透明图的颜色变化。
        bounds = [b for c in delta.split() if (b := c.getbbox())]
        if bounds:
            left = x + min(b[0] for b in bounds)
            top = y + min(b[1] for b in bounds)
            right = x + max(b[2] for b in bounds)
            bottom = y + max(b[3] for b in bounds)
            raise ValueError(f"固定区 {region} 有变化，差异范围 x=[{left},{right}) "
                             f"y=[{top},{bottom})，请恢复基准图层或核对可改范围")


def comparison(original, candidate, out, result):
    if original.samefile(candidate):
        raise ValueError("对照图与候选不能是同一文件")
    read_frame(original)
    out.parent.mkdir(parents=True, exist_ok=True)
    panels = "".join(
        f'<figure><figcaption>{label} · {escape(path.stem)}</figcaption>'
        f'<img alt="{label}" src="{path.resolve().as_uri()}"></figure>'
        for label, path in (("质感原稿", original), ("待评候选", candidate)))
    out.write_text("""<!doctype html><html lang="zh-CN"><meta charset="utf-8">
<title>来自深渊 · 整屏对照</title><style>
body{background:#10161d;color:#e2ebf3;font:15px/1.6 system-ui;margin:18px}
main{display:flex;gap:12px}figure{margin:0;flex:1;min-width:0}
img{width:100%;display:block}figcaption{padding:8px 0;color:#8edbd4}
button{background:#253545;color:white;border:1px solid #507080;padding:6px 12px}
main.full figure{flex:none;width:1672px}header{position:sticky;left:0}
</style><header><button onclick="document.querySelector('main').classList.toggle('full')">
适宽 / 原始像素</button> """ + result + """通过 · 风格与镜头待人工复核
<div>对照光照、材质体积、生态剪影、人物占屏和界面。核对修改范围与本轮目标。</div>
</header><main>""" + panels + "</main></html>", encoding="utf-8")
    return out.resolve()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("image", type=Path)
    parser.add_argument("--base", type=Path, help="基准图，默认全图逐像素比较")
    parser.add_argument("--lock", type=int, nargs=4, action="append",
                        metavar=("X", "Y", "W", "H"), help="固定区域，可重复")
    parser.add_argument("--compare", type=Path, help="并排展示质感原稿，不代替 --base 像素验证")
    parser.add_argument("--out", type=Path, help="检查后生成评审 HTML")
    parser.add_argument("--plan", type=Path, help="可选，本轮继承 JSON，核对原稿和可改项")
    parser.add_argument("--open", action="store_true")
    parser.add_argument("--rain-eco", action="store_true", help="绑定雨隙母版，检查位置和固定区")
    parser.add_argument("--restore-hud", type=Path, help="将雨隙母版固定区另存到新候选 PNG 并复验")
    args = parser.parse_args()
    if args.rain_eco and not args.plan:
        parser.error("--rain-eco 需要 --plan 本次.json")
    if (args.open or args.compare or args.rain_eco) and not args.out:
        parser.error("--open 或 --compare 需要 --out")
    if args.out and (args.out.suffix.lower() != ".html" or args.out.exists()):
        parser.error("选择新的 .html 路径，保留既有送审版本")
    eco = args.rain_eco
    result = "尺寸和指定固定区" if args.base else "仅尺寸"
    try:
        check(args.image, args.base, args.lock)
        if args.plan:
            from 出图前检查 import compile_prompt, rain_master, rain_variant
            import json
            plan = json.loads(args.plan.read_text("utf-8-sig"))
            compile_prompt(plan, rain_eco=eco)
            eco = eco or rain_variant(plan)
            if eco and not args.compare and args.out:
                args.compare = rain_master()
            if not args.compare:
                raise ValueError("--plan 需要 --compare 指定质感原稿和 --out")
            source = Path(__file__).resolve().parents[1] / plan["原稿"]
            if not args.compare.samefile(source):
                raise ValueError("送审原稿与本轮继承文件不一致")
            print("本轮核对范围", "、".join(plan["修改"]), "保留", "、".join(plan["继承"]))
        if args.restore_hud and not eco:
            raise ValueError("--restore-hud 仅用于雨隙同机位生态计划")
        if eco:
            from 雨隙同机位 import LOCKS, positions, restore
            master = rain_master()
            print("相似度与位移", *positions(read_frame(master), read_frame(args.image)))
            if args.restore_hud:
                restore(master, args.image, args.restore_hud)
                args.image = args.restore_hud
                check(args.image, args.base, args.lock)
                positions(read_frame(master), read_frame(args.image))
            check(args.image, master, LOCKS)
            result = "画幅、六处战场位置与十处固定区"
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        parser.error(str(error))
    print(f"{result}通过，未判定风格、镜头或实机还原。")
    if args.out:
        slide = dict(label=args.image.stem, src=args.image.resolve().as_uri(),
                     desc=f"{result}通过，待制作人评审")
        try:
            page = (comparison(args.compare, args.image, args.out, result) if args.compare
                    else build_html("来自深渊 · 整屏送审", [slide], args.out))
        except (ValueError, OSError) as error:
            parser.error(str(error))
        if args.open:
            return launch_windowed(page)


if __name__ == "__main__":
    raise SystemExit(main())
