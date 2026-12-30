"""Validate alternating 2K requests and publish only observed attack times."""
from private_run import captures
from pathlib import Path
import json, re, shutil, hashlib
from PIL import Image, ImageStat

root=Path(__file__).resolve().parent
raw=root/'private'
out=root.parents[1]/'outputs/V0.19-spikes/spike-b-hit-sync'
out.mkdir(parents=True,exist_ok=True)
traces={}
pairs={}
def collect(tag,phase):
    proof=json.loads((raw/f'{tag}.json').read_bytes())
    runs=[]
    for d in captures('p0_*'):
        if not (d/'proof.json').exists() or json.loads((d/'proof.json').read_bytes())!=proof: continue
        file=d/'AbyssV02_90/maps/EntryMap/script/.log/lua_player01_test_account1.log'
        if not file.exists(): continue
        log=file.read_text('utf8')
        if phase and f'SYNC shot={phase} phase={phase}' not in log: continue
        runs.append((d,log))
    d,log=max(runs,key=lambda x:x[0].stat().st_mtime)
    session=(d/'90.session').read_text()
    assert all(x in session for x in ['PRIVATE Abyss30_', 'input=internal-scene-only','-nosound lua_abyss_silent=1 ABYSS_TEST_SILENT=1','PCM silent state=played','workWindows=0 empty=True closed=True'])
    assert 'AUDIO_OFF' in log and 'ISOLATED_COMPLETE' in log and not re.search(r'FRAME_ERROR|HUD_ERROR|stack traceback|\[\s*error\s*\]',log,re.I)
    name=f'{tag}-{phase}'
    for ext,content in [('session',session),('log',log)]:
        (out/f'{name}.{ext}').write_text(content,'utf8')
    shutil.copyfile(d/'proof.json',out/f'{name}.json')
    if not phase: return log
    assert 'LENS nominal=4200' in log and 'x=350.0 y=125.0' in log
    data={i:{} for i in range(1,24)}
    for n,frame,t,event,v in re.findall(r'SYNC n=(\d+) frame=(\d+) t=([\d.]+) (\w+) ([\d.]+)',log):
        item=data[int(n)]
        if event=='line' and float(v)<1:
            item.setdefault('travel',[]).append((int(frame),float(t),float(v)))
            continue
        assert event not in item
        item[event]=(int(frame),float(t),float(v))
    for n,row in data.items():
        assert abs(row['start'][1]-(2.5+(n-1)*.5))<.00001
        if n>=22:
            assert not {'deal','hurt','line'} & row.keys()
            assert f'SYNC verify={n} pending=false bolts=0' in log
            if tag==99105:
                assert row['travel'] and max(x[1] for x in row['travel'])<=float(re.search(fr'SYNC cancel={n} t=([\d.]+)',log)[1])
            continue
        assert row['deal'][2]>0 and row['deal'][:2]==row['hurt'][:2]
        assert row['line'][2]==1
        if (n-1)%3+1!=phase: continue
        idx=(n+2)//3
        assert f'SYNC shot={n} phase={phase}' in log and f'P0SIZE {idx} 2560 1440' in log
        for camera in 'ew':
            src=d/f'{camera}{idx}.png'
            dst=out/f'{tag}-{camera}{n}.png'
            with Image.open(src) as im:
                assert im.size==(2560,1440) and max(ImageStat.Stat(im).stddev)>8
            shutil.copyfile(src,dst)
            pairs[dst.name]=hashlib.sha256(dst.read_bytes()).hexdigest()
        traces[tag,n]=row
    assert 'SYNC verify=22 pending=false bolts=0 hp=1878.378' in log
    assert 'SYNC verify=23 pending=false bolts=0 hp=0.000' in log
    assert f"SYNC weak outline={0xfff5c0 if tag==99104 else 0x3df2e3} hp=1878.378" in log
    return data

bench=collect(99103,0)
hz,p95=re.search(r'LOAD_END count=30 frames=480 hz=([\d.]+) p95=([\d.]+)',bench).groups()
assert float(hz)>=29.8 and float(p95)<=50
for tag in (99104,99105):
    runs=[collect(tag,i) for i in (1,2,3)]
    assert runs[0]==runs[1]==runs[2]
assert len(pairs)==84 and len(set(pairs.values()))==84
(out/'sha256.json').write_text(json.dumps(pairs,indent=2),'utf8')
checks=json.loads((root.parents[1]/'outputs/V0.18/验真/9804/offline/checks.json').read_bytes())
assert len(checks)==23 and not any(checks.values())
(out/'checks.json').write_text(json.dumps(checks,indent=2),'utf8')
rows=[]
for n in range(1,22):
    a,b=(traces[t,n] for t in (99104,99105))
    for key in ('start','deal','hurt'): assert a[key]==b[key]
    def delta(x): return x['line'][0]-x['deal'][0]
    assert delta(a)==5 and delta(b)==0
    def links(tag):
        return ' '.join(f'<a href="{tag}-{c}{n}.png">{label}</a>' for c,label in [('e','引擎'),('w','窗口')])
    rows.append(f"""<tr><td>{n if n<=20 else '破绽'}</td><td>{a['start'][1]:.6f}</td><td>{a['deal'][1]:.6f}</td>
    <td>{a['hurt'][1]:.6f}</td><td>{a['deal'][2]:.6f}</td><td>{a['line'][1]:.6f}</td><td>{b['line'][1]:.6f}</td>
    <td>+{delta(a)*1000/30:.2f} → {delta(b)*1000/30:.2f}</td><td>{links(99104)}</td><td>{links(99105)}</td></tr>""")

def compare(n,title):
    cards=''
    for tag,version in [(99104,'9804 原版'),(99105,'B 候选')]:
        f=f'{tag}-e{n}.png'
        cards+=f'<figure><a href="{f}"><img src="{f}" alt="{version}第{n}击"><div class="crop"><img src="{f}" alt="战区局部"></div></a><figcaption>{version} · 第 {n} 击</figcaption></figure>'
    return f'<h2>{title}</h2><section>{cards}</section>'
page=f"""<!doctype html><html lang="zh-CN"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>直线塔命中同步 · 切片 B</title>
<style>
*{{box-sizing:border-box}}body{{background:#0a1722;color:#eaf3f5;font:16px/1.7 system-ui;margin:auto;max-width:1380px;padding:4vw}}
header,article{{background:#122937;border:1px solid #26404d;border-radius:16px;padding:22px}} h1,h2{{line-height:1.25}}h2{{margin-top:2em}}
a,b,small{{color:#7eead8}}a{{text-underline-offset:4px}}small{{letter-spacing:2px}}section{{display:grid;grid-template-columns:1fr 1fr;gap:18px}}figure{{margin:0;min-width:0}}
img{{width:100%;display:block}}.crop{{margin-top:6px;overflow:hidden;aspect-ratio:530/310;position:relative}}
.crop img{{position:absolute;width:483.019%;left:-241.51%;top:-180.645%}}figcaption{{color:#b8d2da;padding:8px 0}}
div.scroll{{overflow:auto}}table{{white-space:nowrap;width:100%;border-collapse:collapse;font-size:14px;font-variant-numeric:tabular-nums}}th,td{{text-align:right;padding:9px;border-bottom:1px solid #26404d}}td:nth-child(8){{color:#7eead8}}th{{background:#122937}}
@media(max-width:800px){{section{{grid-template-columns:1fr}}}}
</style>
<header><small>来自深渊　/　NATIVE 9804　/　切片 B</small><h1>线头抵达与扣血同步</h1>
<b>Adopt　·　0 / 20 → 20 / 20　·　晚 5 帧 → 同一逻辑帧</b>
<p>疾锋单塔每 0.5 秒出手，攻击同一只冻结、缴械的冲撞怪。视距 4200，画面为 2560 × 1440。点击画面查看原始引擎图。下方局部复用原图，未改色。</p></header>
{compare(1,'普通命中 · 看金线与怪物之间的距离')}
{compare(21,'破绽命中 · 看身体外缘的青色与金色倍伤字')}
<p>第 21 击单独注入破绽状态，未计入 20 击。两版均实际扣 20.270270，受击后约 66 ms 描边缓存由 #FFF5C0 变为 #3DF2E3。窗口采样与引擎截图存在先后差。</p>
<h2>逐击时间 · 逻辑秒</h2><p>起手、实扣、受击入队和伤害在两版逐击相同，合列展示。到达取直线第一次绘制至目标端点。通过线为 ≤1 帧且 ≤33.4 ms。统计反映逻辑调用，不代表显示器或声卡延迟。</p>
<div class="scroll"><table><thead><tr>{''.join('<th>'+x+'</th>' for x in ['击次','起手','实扣','受击','扣血量','原版到达','候选到达','时差 / ms','原版 2K','候选 2K'])}</tr></thead><tbody>{''.join(rows)}</tbody></table></div>
<h2>取消与负载</h2><article>第 22 击于 13.066667 秒越界，HP 保持 1878.378。第 23 击于 13.566667 秒由场景主动击杀目标。两版均无额外实扣、受击或到达事件，待发为空，残留线条为 0。<br>
30 怪 480 帧为 {hz} Hz，P95 {p95} ms。<a href="99103-0.log">压测日志</a> · <a href="checks.json">离线门禁</a> · <a href="sha256.json">图片摘要</a></article>
<p>为避开连续截图漏存，两版各重放三次，每次按序号间隔三击采一组双源图。所有轮次都记录完整时序，相同击次逐一核对。以下链接按采图起始击次排列。</p>
{''.join('<p>'+label+'　'+'　'.join(f'<a href="{tag}-{i}.log">第 {i} 组日志</a> <a href="{tag}-{i}.session">隔离</a>' for i in (1,2,3))+'</p>' for label,tag in [('9804',99104),('候选',99105)])}
</html>"""
(out/'index.html').write_text(page,'utf8')
print(out,len(pairs),hz,p95)
