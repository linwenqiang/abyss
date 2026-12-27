"""《来自深渊》统一窗口化无遮挡看图预览工具。

设计约束（abyss-retro 架构消除）：
1. 默认以 Chrome `--app=... --start-maximized` 启动桌面最大化窗口（保留标题栏与任务栏，绝不 `--start-fullscreen` 霸屏）。
2. 所有切换按钮与说明文字固定放在 16:9 游戏画面之外的顶部独立窄条中，确保 0 像素遮挡游戏顶栏、血条或底栏。
3. 使用阻塞等待启动（等待窗口关闭后退出），配合后台守护调用时不会被 shell 回收进程。
"""

from __future__ import annotations

import argparse
import html
import json
import os
import subprocess
import tempfile
from pathlib import Path

CHROME_CANDIDATES = [
    r"C:\Program Files\Google\Chrome\Application\chrome.exe",
    r"C:\Program Files (x86)\Google\Chrome\Application\chrome.exe",
    r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
    r"C:\Program Files\Microsoft\Edge\Application\msedge.exe",
]

HTML_TEMPLATE = """<!doctype html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>{title}</title>
<style>
*{{box-sizing:border-box;margin:0;padding:0}}
html,body{{
  width:100vw;height:100vh;overflow:hidden;
  background:#090e12;color:#e8eff2;
  font-family:"Microsoft YaHei UI","Microsoft YaHei",sans-serif;
  user-select:none;
  display:flex;flex-direction:column;
}}
/* 顶部独立控制条：与下方游戏画面物理分离，绝不覆盖游戏画布 */
#toolbar{{
  flex:0 0 auto;
  display:flex;align-items:center;gap:8px;flex-wrap:wrap;
  padding:6px 12px;
  background:#121a21;
  border-bottom:1px solid #2c3944;
  z-index:10;
}}
body.hide-bar #toolbar{{display:none}}
.tabs{{display:flex;align-items:center;gap:5px;flex-wrap:wrap}}
button{{
  font:600 12px/1 "Microsoft YaHei UI",sans-serif;
  padding:6px 10px;border-radius:4px;
  border:1px solid #3c4d59;background:#1d2831;color:#cddbe0;
  cursor:pointer;white-space:nowrap;
}}
button:hover{{border-color:#88c8b6;color:#fff}}
button.on{{
  background:linear-gradient(#c9a55d,#9c7b3b);
  border-color:#ffe097;color:#110d05;
}}
#desc{{
  flex:1;min-width:180px;
  font-size:12px;color:#b8cad2;
  white-space:nowrap;overflow:hidden;text-overflow:ellipsis;
}}
#desc b{{color:#ffe097;margin-right:6px}}
.keys{{font-size:11px;color:#8297a2;white-space:nowrap}}
/* 纯净游戏画面视口：100% 不被任何看图控件遮挡 */
#stage{{
  flex:1 1 auto;min-height:0;
  width:100%;
  background:#000;
  display:flex;align-items:center;justify-content:center;
  overflow:hidden;
}}
#img{{
  width:100%;height:100%;
  object-fit:contain;display:block;
}}
</style>
</head>
<body>
<div id="toolbar">
  <div class="tabs" id="tabs"></div>
  <div id="desc"></div>
  <span class="keys">1–9 切图 · ←/→ 翻页 · H 隐藏顶栏</span>
  <button id="fullBtn" title="双击画面或按 F 全屏，Esc 退出">全屏看图</button>
  <button id="hideBtn" title="快捷键 H">隐藏顶栏</button>
</div>
<div id="stage">
  <img id="img" src="" alt="游戏画面预览">
</div>
<script>
const SLIDES = {slides_json};
SLIDES.forEach(s => {{ const im = new Image(); im.src = s.src; }});
let idx = 0;
const tabsEl = document.getElementById('tabs');
const descEl = document.getElementById('desc');
const imgEl = document.getElementById('img');
const hideBtn = document.getElementById('hideBtn');

SLIDES.forEach((s, i) => {{
  const b = document.createElement('button');
  b.textContent = `${{i + 1}} · ${{s.label}}`;
  b.addEventListener('click', () => show(i));
  tabsEl.appendChild(b);
}});

function show(i) {{
  idx = (i + SLIDES.length) % SLIDES.length;
  const s = SLIDES[idx];
  imgEl.src = s.src;
  descEl.innerHTML = s.desc ? `<b>${{s.label}}</b>${{s.desc}}` : `<b>${{s.label}}</b>`;
  [...tabsEl.children].forEach((b, k) => b.classList.toggle('on', k === idx));
}}

hideBtn.addEventListener('click', () => document.body.classList.toggle('hide-bar'));
const stage = document.getElementById('stage');
function toggleFull() {{
  if (document.fullscreenElement) return document.exitFullscreen();
  return stage.requestFullscreen();
}}
document.getElementById('fullBtn').addEventListener('click', toggleFull);
stage.addEventListener('dblclick', toggleFull);
document.addEventListener('keydown', e => {{
  if (e.key.toLowerCase() === 'f' && !e.repeat && !e.ctrlKey && !e.altKey && !e.metaKey) {{
    toggleFull();
    return;
  }}
  if (e.key >= '1' && e.key <= '9') {{
    const n = Number(e.key) - 1;
    if (n < SLIDES.length) show(n);
  }} else if (e.key === 'ArrowRight' || e.key === ' ') {{
    e.preventDefault(); show(idx + 1);
  }} else if (e.key === 'ArrowLeft') {{
    show(idx - 1);
  }} else if (e.key.toLowerCase() === 'h') {{
    document.body.classList.toggle('hide-bar');
  }}
}});

if (SLIDES.length) show(0);
</script>
</body>
</html>
"""


def find_browser() -> str | None:
    for candidate in CHROME_CANDIDATES:
        if os.path.exists(candidate):
            return candidate
    return None


def parse_slide_arg(raw: str) -> dict[str, str]:
    # Format: "标签|路径|可选说明" 或 "标签=路径"
    if "|" in raw:
        parts = raw.split("|", 2)
        label = parts[0].strip()
        p = Path(parts[1].strip()).resolve()
        desc = parts[2].strip() if len(parts) > 2 else ""
    elif "=" in raw:
        label, path_str = raw.split("=", 1)
        label = label.strip()
        p = Path(path_str.strip()).resolve()
        desc = ""
    else:
        p = Path(raw.strip()).resolve()
        label = p.stem
        desc = ""
    if not p.exists():
        raise FileNotFoundError(f"预览图片不存在: {p}")
    return {"label": label, "src": p.as_uri(), "desc": desc}


def build_html(title: str, slides: list[dict[str, str]], out_html: Path) -> Path:
    out_html.parent.mkdir(parents=True, exist_ok=True)
    rendered = HTML_TEMPLATE.format(
        title=html.escape(title),
        slides_json=json.dumps(slides, ensure_ascii=False),
    )
    out_html.write_text(rendered, encoding="utf-8")
    return out_html


def launch_windowed(out_html: Path) -> int:
    browser = find_browser()
    url = out_html.resolve().as_uri()
    if browser:
        profile_dir = Path(tempfile.gettempdir()) / "abyss-windowed-viewer-profile"
        profile_dir.mkdir(parents=True, exist_ok=True)
        cmd = [
            browser,
            f"--user-data-dir={profile_dir}",
            "--no-first-run",
            "--no-default-browser-check",
            f"--app={url}",
            "--start-maximized",
        ]
        # 阻塞等待直到用户关闭窗口，避免调用端退出时子窗口被意外回收
        return subprocess.run(cmd, check=False).returncode
    os.startfile(str(out_html.resolve()))  # type: ignore[attr-defined]
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="《来自深渊》窗口化零遮挡看图预览工具")
    parser.add_argument("--title", default="来自深渊 · 画面评审", help="窗口标题")
    parser.add_argument("--out", required=True, help="生成的 HTML 预览文件路径")
    parser.add_argument(
        "--slide",
        action="append",
        default=[],
        help="添加一张预览图，格式：'标签|图片路径|说明' 或 '标签=图片路径' 或直接传图片路径",
    )
    parser.add_argument("--manifest", help="可选 JSON 列表路径（元素含 label, path, desc）")
    parser.add_argument("--open", action="store_true", help="生成后以最大化窗口化打开预览")
    args = parser.parse_args()

    slides: list[dict[str, str]] = []
    if args.manifest:
        raw_items = json.loads(Path(args.manifest).read_text(encoding="utf-8"))
        for item in raw_items:
            p = Path(item["path"]).resolve()
            if not p.exists():
                raise FileNotFoundError(f"预览图片不存在: {p}")
            slides.append({
                "label": item.get("label", p.stem),
                "src": p.as_uri(),
                "desc": item.get("desc", ""),
            })
    for raw in args.slide:
        slides.append(parse_slide_arg(raw))

    if not slides:
        raise SystemExit("至少需要提供一张 --slide 或 --manifest 图片")

    out_path = build_html(args.title, slides, Path(args.out))
    print(f"PREVIEW_HTML={out_path.resolve()}")
    if args.open:
        return launch_windowed(out_path)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
