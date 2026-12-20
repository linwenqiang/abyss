"""Run python -B tower_ui/reference.py to refresh the 1:1 HTML composition."""
from pathlib import Path
import os,sys
here=Path(__file__).resolve().parent
sys.path.insert(0,str(here.parent))
from ui_assets import ART,tables,tower_controls

panel=tables()['panels']['10A']
layers,_=tower_controls(panel)
base=Path(os.path.relpath(ART,here)).as_posix()
samples={'塔伤害':'塔伤害 15','射程':'射程 600','建筑者攻击':'主角攻击 48'}
html=['<!doctype html><html lang="zh-CN"><meta charset="utf-8">',
      '<title>射击塔调试区 · 默认值合成参考</title>',
      '<style>body{margin:0;font-family:"Microsoft YaHei",sans-serif}img,span{position:absolute;display:grid;place-items:center;white-space:nowrap}</style>',
      f'<img src="{base}/10A-对局.png" width="1672" height="941" alt="对局调试页">']
for layer in layers:
    x,y,w,h=(layer[k] for k in 'xywh')
    css=f"left:{panel['x']+x}px;top:{panel['y']+y}px;width:{w}px;height:{h}px"
    if layer['key']=='动态':
        text=layer['text']
        css+=f";font-size:{layer['size']}px;color:{layer['color']};font-weight:{700 if layer['bold'] else 400}"
        html.append(f'<span style="{css}">{samples.get(text,text)}</span>')
    else:
        html.append(f'<img src="{base}/png/side0.png" style="{css}" alt="">')
(here/'合成参考.html').write_text('\n'.join(html+['</html>','']),encoding='utf8')
