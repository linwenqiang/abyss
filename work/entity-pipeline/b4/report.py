"""Create a local evidence page after the exact release has passed its private cold launch."""
from pathlib import Path
import json,sys,shutil,subprocess
from ship import NATIVE,OUT,NAME,MAP,sha,HERE
run,smoke=[OUT/name for name in sys.argv[1:]]
out=OUT/'验真/9501'
result=json.loads((out/'verdict.json').read_bytes())
assert result['run']==run.name and not result['result']['failures']
data=result['data']
proof=json.loads((NATIVE/'build.json').read_bytes())
assert proof['gmp']==sha(next((smoke/NAME/MAP).glob('*.gmp')))==sha(next((NATIVE/NAME/MAP).glob('*.gmp')))
session=(smoke/'9501.session').read_text()
assert 'PLAY verified=Native-9501' in session and 'workWindows=0 empty=True closed=True' in session
shutil.copyfile(smoke/'9501.session',out/'cold.session')
shutil.copyfile(NATIVE/'build.json',out/'build.json')
stage=run/'AbyssV02_90'
for f,h in proof['source'].items():
    assert sha(NATIVE/NAME/MAP/'script'/f)==h
    path=stage/MAP/'script'/f
    if f=='main.lua':
        code=(NATIVE/NAME/MAP/'script'/f).read_text('utf8')
        probe=(HERE/'probe.lua').read_text('utf8').replace('PREFIX',run.name)
        assert path.read_text('utf8')==code.replace('-- PRIVATE_READBACK',probe)
    else:assert sha(path)==h
for f,h in (proof['textures']|proof['monsters']).items():
    assert sha(NATIVE/NAME/f)==h,f
    if f=='custom/CustomImportRepo.local/resource.repository':
        sys.path.insert(0,str(HERE.parents[1]/'merge-gate'))
        from verify_release_gate import compare_xml
        compare_xml(NATIVE/NAME/f,stage/f)
        compare_xml(NATIVE/NAME/f,smoke/NAME/f)
    else:assert sha(stage/f)==h==sha(smoke/NAME/f),f
preview=out/'bonewhale_preview.mp4'
assert preview.stat().st_size>500000
names=['玩家接触与起手','向左冲抵构筑','环潮前摇','破绽反击','纵向浪脊','向上抵墙','向右抵墙','向下抵墙','30 怪同屏','寒潮爆发']
html="""<!doctype html><html lang="zh"><meta charset="utf-8"><title>寒渊骨鲸 · 9501 验真</title>
<style>body{background:#071725;color:#dfedf0;font:17px/1.7 system-ui;margin:4% auto;width:92%;max-width:1600px}
video{width:100%;max-height:75vh}a,h2{color:#75dfef}img{width:49.6%}code{overflow-wrap:anywhere}
p{max-width:78em}h1{letter-spacing:.08em}</style>
<h1>寒渊骨鲸 · Native 9501</h1>
<video controls muted preload="metadata" src="bonewhale_preview.mp4"></video>
<p>窗口实录 9 秒，按采样时间保帧输出 24 fps，非渲染帧率。私桌禁声，未验证实际听感。点击画面打开 2560 × 1440 原图。</p>"""
text=f"""# 寒渊骨鲸 · Native-9501 验真

试玩用右键移动，空格攻击，R 重开。先侧移避开直浪，退出环潮，再靠近反击。

生产提交 {proof['commit']}，试玩 GMP {proof['gmp']}。冷启 {smoke.name}，私桌执行 Play.cmd 副本，将启动请求转给挂作业的隔离客户端。非前台双击或物理鼠标测试。

诊断运行 {run.name}，GMP {sha(next((stage/MAP).glob('*.gmp')))}。仅 main.lua 加入探针，已比对原脚本、探针、模型与贴图摘要，运行后重排的资源索引按 merge-gate 全字段比较。独立非活动桌面，内部自动场景，工作桌面窗口 0，进程树已回收。窗口与引擎按序号配对，非严格同帧。4200 视距（引擎读数 42），2K 无边框。

原生半径读回鲸 330、玩家 50，玩家中心接触约 381，四向抵达构筑中心距 440，最短角差 0°。使用保守圆形包络和 5 cm 分步阻挡，非逐骨骼物理。四座为同一基础构筑，未单测其他墙塔变体。两招各预警 1.2 秒，受击扣 75，普攻 80，破绽 160。

30 只附加小怪同屏播放动作，150 次逻辑回调 / 5 游戏秒 = {data['hz']:.1f} Hz。未开启 30 只独立寻路 AI，未测 GPU 帧率或复杂战场预算。血条固定上沿，插件查色带和双源完整性，实际遮挡需复核原图。音效调用随鲸体，私桌 -nosound 无可听性证据，未改系统音量。视觉品质和手感待三哥试玩。

首轮零碰撞半径、模型偏轴、丢图及缺伤害回执已分别纳入回归。原生粒子句柄仅证明创建成功。靶场保留草地底图，未验正式地图、多人和长局。
"""
(out/'验收报告.md').write_text(text,'utf8')
html+='<p>'+'</p><p>'.join(text.split('\n\n')[1:])+'</p>'
html+='<a href="verdict.json">判据与实测值</a> · <a href="engine.log">引擎日志</a> · <a href="90.session">隔离记录</a> · <a href="cold.session">冷启</a>'
for i,name in enumerate(names,1):
    html+=f'<h2>{i:02}　{name}</h2><p>左 · 引擎　 /　右 · 窗口</p>'
    for side in ('engine','window'):
        file=f'{side}-{i}.png'
        html+=f'<a href="{file}"><img loading="lazy" src="{file}"></a>'
(out/'index.html').write_text(html+'</html>','utf8')
