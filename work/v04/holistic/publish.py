"""Offline cut sheet and signed-off evidence inventory. Only local files are referenced."""
import json,sys,hashlib,re
from pathlib import Path
from PIL import Image
import numpy as np
folder=Path(__file__).resolve().parent
out=folder.parents[2]/'outputs/V0.20-holistic-biomes'
names=['原版 9901','深渊晶窟','幽林苔石','沉渊圣殿']
read=lambda p:json.loads(p.read_bytes())
data=[]
for i in range(4):
    d=out/f'v{i}'
    m=read(d/'metrics.json')
    m['name']=names[i]
    m['offline']=read(d/'offline/checks.json')
    assert len(m['offline'])==23 and not any(m['offline'].values())
    if i:
        if (d/'verified.json').exists():m['proof']=read(d/'verified.json')
        m['spent']=(d/'spent.txt').is_file()
        m['cold']=(d/'cold/launch.json').is_file()
        m['video']=read(d/'video.json')
        if '--draft' not in sys.argv:
            assert m['spent'] and m['cold'] and read(d/'cold/launch.json')['gmp']==m['proof']['gmp']
            assert 'workWindows=0 empty=True closed=True' in (d/'cold/9901.session').read_text()
            assert m['proof']['scales']==47 and max(abs(x) for a in m['seams'] for x in a)<3
    data.append(m)
board=(folder/'board.html').read_text('utf8').replace('__DATA__',json.dumps(data,ensure_ascii=False))
(out/'index.html').write_text(board,'utf8')
if '--draft' in sys.argv:sys.exit()
(out/'metrics.json').write_text(json.dumps(data,indent=2,ensure_ascii=False),'utf8')
def stat(a):return ' / '.join(f'{x:.2f}' for x in a)
rows=[]
for m in data:
    a=m['e'];p=m.get('proof')
    score=lambda n:'—' if not p else '%.3f / %.2f'%tuple(p['bench'+str(n)])
    rows.append('| '+' | '.join([m['name'],f"{a['edges'][2]:.2f}",f"{np.mean(np.abs(a['edges'])):.2f}",f"{a['hue']:.2f}°",stat(a['contact']),stat(a['contrast']),stat([a[0] for a in m['seams']]),score(1),score(2)])+' |')
failed=[m['name']+' 第'+str(k)+'轮' for m in data[1:] for k in (1,2) if (b:=m['proof']['bench'+str(k)])[0]<29.8 or b[1]>50]
status='未达门槛的场次为'+'、'.join(failed)+'。' if failed else '六轮均达到门槛。'
text="""# V0.20 整体生态 · 三套实机样板

[打开离线选片看板](index.html)　｜　[双源数据与证据索引](metrics.json)

建议先看幽林苔石。该机位下，活木与矿脚都比邻地暗，地表冷暖变化在三套里最大。沉渊圣殿的直切退台最醒目，近景有重复方砖。深渊晶窟的晶面有时亮过地表，矿脚暗差仍为负，不能判为完全消除漂浮感。三套保留为候选。

| 样板 | 西侧 E 地减岩 | 八向绝对差均值 | 色相跨度 | 活木 / 矿暗差 | 暗怪 / 英雄 / 塔 | 横 / 竖缝 | 第一轮 Hz / P95 ms | 第二轮 Hz / P95 ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
"""+'\n'.join(rows)+"""

引擎原图，亮度均用 255 级。地岩、角色和色相沿用 R2 固定框。晶面、菌盖与旧取景框重叠时，差值包含几何变化。底座暗差取中心下方扇区近邻减脚下，富矿按 1.42 倍计算，避开左侧移动怪。窗口帧与引擎帧独立采样，详见看板。幽林八向有绿色阈值命中，需结合苔面和旧草地区分，不能用绿色像素直接判穿帮。

### 资产与玩法

- 深渊晶窟采用裂岩嵌晶、青紫伞冠、盘根活木、三叉矿床、缺角对柱火盆与半埋晶砾。
- 幽林苔石采用水平层岩、根须与苔裙、双层菌冠和垂藤、抱石根盘、露矿核、苔蚀石柱和低阶。湿石与根须合批。
- 沉渊圣殿采用退台板岩、旧金边、尖柏与石苔、碎砖根盘、楔矿和双层圆坛。湿痕由地表 Mix 控制。
- 每套 128 个重建模型资源，含 124 个原分区批次及活木、矿床、采空残桩和火盆组。小石和部分茎叶保留旧轮廓。三槽 20–28 m 回混，营地保留原烘焙 AO。接地片与网格一起替换。为避免整片描边，取消了富矿原生轮廓线，保留晶面与标签。只改三盏原灯参数及静态雾、Bloom、调色，未增加逐帧 Lua、灯或实时阴影。沿用 ±5000 边界与原碰撞格，未逐块重算新外形的碰撞。

### 验真

L0–L2 每套 23/23，含 100 种子。L3 实机每套 grid 47 组缩放方差为零，场景常驻氛围 4 组。每轮 30 怪 × 480 逻辑帧，要求 ≥29.8 Hz 且 P95 ≤50.0 ms。"""+status+"""采空、吞噬、再生和移除另用封包 Lua 离线检查。私桌同机位用吞噬触发库存归零，拍摄残桩、活木再生与矿点移除。实机在三重静音、非活动私桌与内部场景完成，全部工作桌面窗口为 0，进程树已回收。视频取独立窗口单调时间戳最近帧，14 秒、2K、30 fps、静音 H.264，未插帧。三套独立目录沿用内部版本 Native-9901，入口在上一级 outputs。未合并、未推送。
"""
(out/'结论.md').write_text(text,'utf8')
inventory={}
for path in out.rglob('*'):
    if not path.is_file() or 'Native-9901' in path.parts or path.name=='sha256.json':continue
    inventory[path.relative_to(out).as_posix()]=hashlib.sha256(path.read_bytes()).hexdigest()
(out/'sha256.json').write_text(json.dumps(inventory,indent=2,ensure_ascii=False),'utf8')
print(status,len(inventory))
