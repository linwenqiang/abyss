"""Native-9804 + B versus isolated A. Preserve original dual-source PNGs."""
from private_run import captures
from pathlib import Path
import cv2 as cv, numpy as np, re, json, hashlib, shutil
root=Path(__file__).resolve().parent
raw=root/'private'
out=root.parents[1]/'outputs/V0.19-spikes/spike-a-visual-contrast'
out.mkdir(exist_ok=True,parents=True)
def load(tag):
    proof=json.loads((raw/f'{tag}.json').read_bytes())
    d=next(d for d in captures('p0_*') if (d/'proof.json').is_file() and json.loads((d/'proof.json').read_bytes())==proof)
    session=(d/'90.session').read_text()
    log=next((d/'AbyssV02_90/maps/EntryMap/script/.log').glob('lua_player01*.log')).read_text('utf8')
    assert all(v in session for v in ('PRIVATE Abyss30_', 'input=internal-scene-only','-nosound lua_abyss_silent=1 ABYSS_TEST_SILENT=1','PCM silent state=played','workWindows=0 empty=True closed=True'))
    assert 'AUDIO_OFF' in log and 'ISOLATED_COMPLETE' in log and 'LENS nominal=4200' in log
    assert not re.search(r'FRAME_ERROR|HUD_ERROR|stack traceback|\[\s*error\s*\]',log,re.I)
    for name,ext in [('window.csv','csv'),('proof.json','json'),('90.session','session')]:
        shutil.copyfile(d/name,out/f'{tag}.{ext}')
    (out/f'{tag}.log').write_text(log,'utf8')
    return d,log,proof
def read(f):
    a=cv.imdecode(np.fromfile(f,np.uint8),cv.IMREAD_COLOR)
    assert a.shape==(1440,2560,3) and a.std()>8
    return a
def stats(p):
    y=p@[.0722,.7152,.2126]
    return [round(float(v),5) for v in (y.mean(),cv.cvtColor(p,cv.COLOR_BGR2HSV)[:,:,1].mean()/2.55,np.abs(y-cv.GaussianBlur(y,(5,5),1)).mean())]
boxes=[('暗区怪物',2130,689,2010,689),('暖区英雄',1260,673,1190,673),('暖区构筑',1350,700,1340,805)]
def measure():
    base,trial=(load(t) for t in (99301,99302))
    assert [k for k,v in base[2]['source'].items() if trial[2]['source'][k]!=v]==['main.lua']
    assert base[2]['scene_sha256']==trial[2]['scene_sha256']
    for _,log,_ in (base,trial):
        assert 'time=19.2000' in log and 'height=305.00 range=1170.00 intensity=570.00' in log
        assert 'kind=ram world=1340.000,105.000 screen=2149.923,720.000 yaw=90.00 pose=idle1' in log
        assert 'kind=exposed' in log and 'outline=4059875' in log
    def pose(log):return re.findall(r'(?:LUMA |P0SHOT ).*',log)
    assert pose(base[1].replace('outline=11529048','outline=12844908'))==pose(trial[1])
    assert 'outline=11529048' in base[1] and 'outline=12844908' in trial[1]
    hashes,metrics,delta={},[],[]
    ref=read(base[0]/'e1.png')
    for c in 'ew':
        for i in range(1,12):
            images=[]
            for tag,(d,log,_) in zip((99301,99302),(base,trial)):
                assert f'P0SIZE {i} 2560 1440' in log
                f=out/f'{tag}-{c}{i}.png'
                shutil.copyfile(d/f'{c}{i}.png',f)
                hashes[f.name]=hashlib.sha256(f.read_bytes()).hexdigest()
                images.append(read(f))
            diff=cv.absdiff(*images)
            roi=diff[230:940,650:1510]
            delta.append([c,i,round(float(diff.mean()),5),round(float(roi.mean()),5),int(roi.max())])
            if i!=1:continue
            for label,x,y,a,b in boxes:
                pair=[]
                for im in images:
                    fit=cv.matchTemplate(im[y-12:y+52,x-12:x+52],ref[y:y+40,x:x+40],cv.TM_CCOEFF_NORMED)
                    _,score,_,(dx,dy)=cv.minMaxLoc(fit)
                    dx,dy=dx-12,dy-12
                    assert score>.8,(label,score)
                    obj=stats(im[y+dy:y+dy+40,x+dx:x+dx+40])
                    bg=stats(im[b:b+40,a:a+40])
                    pair.append(dict(obj=obj,bg=bg,diff=round(abs(obj[0]-bg[0]),5),shift=[dx,dy],fit=round(score,5)))
                metrics.append(dict(source=c,label=label,pair=pair,gain=round(pair[1]['diff']-pair[0]['diff'],5),hf=round(100*(pair[1]['bg'][2]/pair[0]['bg'][2]-1),4)))
            print('warm white',c,[int((im[630:790,1200:1470]==255).all(2).sum()) for im in images])
            print('outline',c,[stats(im[660:780,2080:2220])[0] for im in images])
    assert len(hashes)==44
    for name,record in [('sha256',hashes),('samples',metrics),('delta',delta)]:
        (out/f'{name}.json').write_text(json.dumps(record,ensure_ascii=False,indent=2),'utf8')
    print(metrics,delta)
    return metrics

def publish():
    metrics=measure()
    _,log,proof=load(99303)
    assert proof['source']==json.loads((out/'99302.json').read_bytes())['source']
    bench=re.search(r'LOAD_END count=30 frames=480 hz=([\d.]+) p95=([\d.]+)',log)
    assert bench and float(bench[1])>=29.8 and float(bench[2])<=50
    checks=json.loads((out/'candidate-checks.json').read_bytes())
    assert len(checks)==23 and not any(checks.values())
    assert all(m['pair'][0]['diff']<25 and m['gain']<5 for m in metrics if m['label']=='暗区怪物')
    rows=''
    for m in metrics:
        a,b=m['pair']
        def values(k,i):
            return f"{a[k][i]:.3f} → {b[k][i]:.3f}"
        rows+=f"""<tr><td>{'引擎' if m['source']=='e' else '窗口'}</td><td>{m['label']}</td>
        <td>{values('obj',0)}</td><td>{values('bg',0)}</td><td>{a['diff']:.3f} → {b['diff']:.3f}</td>
        <td>{m['gain']:+.3f}</td><td>{values('obj',1)}</td><td>{values('bg',1)}</td>
        <td>{values('obj',2)}</td><td>{values('bg',2)}</td><td>{m['hf']:+.3f}%</td></tr>"""
    page="""<!doctype html><html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>暗区分离度 · 切片 A 双源对照</title>
<style>
*{box-sizing:border-box}body{margin:auto;max-width:1540px;padding:3vw;color:#e6f2f5;background:#091521;font:16px/1.65 system-ui}
header,article{padding:22px;background:#102735;border-radius:14px;border:1px solid #254351}
a,b,small{color:#8be6dd}strong{color:#ffcb80}h1,h2{line-height:1.2}
nav{display:flex;gap:12px;align-items:center;flex-wrap:wrap;margin:20px 0}
button,select{background:#173c4c;color:white;border:1px solid #437884;border-radius:8px;padding:9px;font:inherit;cursor:pointer}
.stage{--cut:50%;aspect-ratio:16/9;position:relative;overflow:hidden;background:#030911}
.stage img{width:100%;height:auto;position:absolute;left:0;top:0}
.stage div{position:absolute;inset:0;clip-path:inset(0 0 0 var(--cut))}
.stage:after{content:'';position:absolute;left:var(--cut);top:0;bottom:0;width:2px;background:#eeffff;box-shadow:0 0 6px #000;pointer-events:none}
.stage input{position:absolute;inset:0;margin:0;width:100%;height:100%;cursor:ew-resize;opacity:0}
.stage:focus-within{outline:2px solid #8be6dd}
#detail{aspect-ratio:720/300}#detail img{width:355.5556%;left:-241.67%;top:-185%}
.labels{display:flex;justify-content:space-between;padding:8px 0}
.scroll{overflow:auto}table{border-collapse:collapse;white-space:nowrap;font-variant-numeric:tabular-nums;font-size:14px}
td,th{padding:10px;text-align:right;border-bottom:1px solid #294557}th{background:#173443}td:nth-child(6){color:#ffcd86}
</style>
<header><small>来自深渊　/　切片 A　/　原始 2560 × 1440</small>
<h1>暗区怪物与地面拉开了多少亮度差？</h1>
<strong>Reject · 描边已撤回</strong>　引擎 +0.553，窗口 +0.427，目标 ≥5。只调整常态描边 RGB 各 +20，冷光保持 570。
<p>样本距第三盏冷光 1818.85 cm，超过 1170 cm 半径。对照双方均保留切片 B。日时 19.20，种子 17，视距 4200。</p></header>
<nav><select id="stream" aria-label="图源"><option value="e">引擎原帧</option><option value="w">独立窗口帧</option></select>
<select id="view" aria-label="视角"></select><button id="base">只看基线</button><button id="mid">居中</button><button id="trial">只看候选</button></nav>
<div class="labels"><a id="left">左 · B 基线原图</a><a id="right">右 · A 候选原图</a></div>
<div class="stage" id="full"></div>
<p>拖动画面分界线或使用方向键。两侧原图按同一比例显示，独立窗口采样有时差。</p>
<section id="zoom"><h2>暗区局部</h2><div class="stage" id="detail"></div></section>
<h2>对象与邻地 · 基线 → 候选</h2>
<div class="scroll"><table><thead><tr><th>图源</th><th>取样</th><th>对象 Y′</th><th>邻地 Y′</th><th>绝对差</th><th>增益</th><th>对象 S %</th><th>邻地 S %</th><th>对象高频</th><th>邻地高频</th><th>地表变化</th></tr></thead><tbody>ROWS</tbody></table></div>
<p>第 1 帧。40 × 40 px 对象框对齐偏移均为 0。Y′ 采用 0.2126 R + 0.7152 G + 0.0722 B。S 是 HSV 饱和度。高频取与 5 × 5、σ=1 高斯模糊的平均绝对差。差值先计算后显示，末位可能有舍入差。</p>
<article><b>护栏</b>　暖区整白像素 0，首领蓄力圈与破绽倒计时在两版均可见，青边缓存均为 #3DF2E3。八向边界取景一致，未见新增草地或裁切。30 怪 480 帧 HZ Hz / P95 PCTL ms，23 组离线通过。</article>
<p><a href="结论.md">结论</a>　<a href="samples.json">原始度量</a>　<a href="sha256.json">图片摘要</a>　<a href="candidate-checks.json">门禁</a>　<a href="../spike-b-hit-sync/index.html">B 命中</a>　<a href="../spike-c-monster-ui/index.html">C 首领</a></p>
<p id="proof"></p>
<script>
const $=s=>document.querySelector(s),stages=document.querySelectorAll('.stage');
['营地与暗区','首领蓄力','破绽青边','东','北','西','南','东北','西北','西南','东南'].forEach((n,j)=>$('#view').add(new Option(n,j+1)));
function set(v){for(let s of stages){s.style.setProperty('--cut',v+'%');s.querySelector('input').value=v}}
for(let s of stages){
 s.innerHTML='<img alt="B 基线"><div><img alt="A 候选"></div><input type="range" aria-label="基线占比" min="0" max="100" value="50">';
 s.querySelector('input').oninput=e=>set(e.target.value);
}
function update(){
 const n=$('#view').value,tail='-'+$('#stream').value+n+'.png';
 $('#zoom').hidden=n!=='1';
 for(let s of stages){let imgs=s.querySelectorAll('img');imgs[0].src=$('#left').href='99301'+tail;imgs[1].src=$('#right').href='99302'+tail}
}
$('#view').onchange=$('#stream').onchange=update;
$('#base').onclick=()=>set(100);$('#mid').onclick=()=>set(50);$('#trial').onclick=()=>set(0);update();
['B 基线','A 候选','压测'].forEach((s,i)=>{let t=99301+i;$('#proof').innerHTML+=s+' <a href="'+t+'.log">日志</a> <a href="'+t+'.session">隔离</a>　'});
</script></html>"""
    (out/'index.html').write_text(page.replace('ROWS',rows).replace('HZ',bench[1]).replace('PCTL',bench[2]),'utf8')
if __name__=='__main__':
    publish()
