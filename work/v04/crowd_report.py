from private_run import captures
from pathlib import Path
import cv2 as cv, numpy as np, random, time, json, re, shutil, hashlib
root=Path(__file__).resolve().parent
private=root/'private'
out=root.parents[1]/'outputs/V0.19-spikes/spike-c-monster-ui'
out.mkdir(parents=True,exist_ok=True)
def detect(im):
    """No access to the frame id, unit coordinates or source version."""
    b,g,r=cv.split(im)
    y8=cv.cvtColor(im,cv.COLOR_BGR2GRAY)
    red=((r>185)&(g<110)&(b<70)).astype('uint8')
    options=[]
    for x,y,w,h,_ in cv.connectedComponentsWithStats(red)[2]:
        if not (35<=w<=125 and 4<=h<=12 and 185<y<1190 and 65<x<2420): continue
        cy=y+h//2
        # 86 logical pixels at 1440p. Track border stays dark even on a wounded unit.
        upper=y8[cy-9:cy-3,x:x+121].min(axis=0)
        lower=y8[cy+4:cy+10,x:x+121].min(axis=0)
        edge=float(np.mean((upper<35)&(lower<35)))
        # Three light prongs separated by two darker notches. No hue test.
        p=x-27
        strip=y8[cy-10:cy-4]
        def bright(dx): return strip[:,p+dx-2:p+dx+3].mean()
        contrast=min(bright(-15),bright(0),bright(15))-max(bright(-8),bright(8))
        crown=contrast>50
        options.append((edge+.5*crown, int(x+60),int(cy),bool(crown),round(edge,3),round(float(contrast),1)))
    return max(options,default=(0,0,0,False,0,0))
def directory(tag):
    proof=json.loads((private/f'{tag}.json').read_bytes())
    return next(d for d in captures('p0_*') if (d/'proof.json').is_file() and json.loads((d/'proof.json').read_bytes())==proof)
def blind():
    frames=[(tag,i) for tag in (99211,99212) for i in range(1,21)]
    random.Random(20261229).shuffle(frames)
    response=[]
    folders={t:directory(t) for t in (99211,99212)}
    for t,i in frames:
        im=cv.imdecode(np.fromfile(folders[t]/f'e{i}.png',np.uint8),cv.IMREAD_COLOR)
        assert im.shape==(1440,2560,3)
        start=time.perf_counter()
        result=detect(im)
        response.append([t,i,*result,round(1000*(time.perf_counter()-start),2)])
    (out/'blind.json').write_text(json.dumps(response,indent=2),'utf8')
    return response

def gather(t):
    d=directory(t)
    log=next((d/'AbyssV02_90/maps/EntryMap/script/.log').glob('lua_player01*.log')).read_text('utf8')
    session=(d/'90.session').read_text()
    assert all(x in session for x in ('PRIVATE Abyss30_', '-nosound lua_abyss_silent=1 ABYSS_TEST_SILENT=1','input=internal-scene-only','PCM silent state=played','workWindows=0 empty=True closed=True'))
    assert 'AUDIO_OFF' in log and 'LENS nominal=4200' in log and 'ISOLATED_COMPLETE' in log
    assert not re.search(r'FRAME_ERROR|HUD_ERROR|stack traceback|\[\s*error\s*\]',log,re.I)
    for f,ext in [('90.session','session'),('window.csv','csv'),('proof.json','json')]:
        shutil.copyfile(d/f,out/f'{t}.{ext}')
    (out/f'{t}.log').write_text(log,'utf8')
    return log

def overlap(a,b):
    x,y,w,h=a
    X,Y,W,H=b
    return x<X+W and X<x+w and y<Y+H and Y<y+h

def evidence(answers):
    meta={}
    hashes={}
    ref=cv.imdecode(np.fromfile(directory(99212)/'e1.png',np.uint8),0)[499:525,1196:1231]
    for t in (99211,99212):
        d=directory(t)
        log=gather(t)
        for i in range(1,21):
            body=re.findall(fr'BODIES {i} ([^\n]+)',log)
            raw=[s.split(',') for s in ';'.join(body).split(';')]
            assert len(raw)==len({s[0] for s in raw})==30 and len([s for s in raw if s[1]=='boss'])==1
            assert all(len(s)==10 and 0<float(s[4])<2560 and 0<float(s[5])<1440 for s in raw)
            bars=[list(map(float,s[-4:])) for s in raw]
            assert all(not overlap(a,b) for j,a in enumerate(bars) for b in bars[:j])
            boss=next(bar for s,bar in zip(raw,bars) if s[1]=='boss')
            x,y,w,h=boss
            assert 130<w<133 and all(90<bar[2]<93 for bar in bars if bar!=boss)
            m=re.search(fr'CROWD n={i} t=([\d.]+) alive=30 onscreen=30 drop=0 dup=0 top=true charge=(\w+) weak=(\w+) warn=(\S+)',log)
            sec,charge,weak,warn=m.groups()
            box=[x-50,y-11,w+51,h+22]
            assert not overlap(box,[880,75,800,84])
            if weak=='true':
                a,b,W,H=map(float,warn.split(','))
                assert not overlap(box,[a-W/2,b-H/2,W,H])
            assert f'P0SIZE {i} 2560 1440' in log
            scores=[]
            for stream in 'ew':
                f=out/f'{t}-{stream}{i}.png'
                shutil.copyfile(d/f'{stream}{i}.png',f)
                pixels=f.read_bytes()
                hashes[f.name]=hashlib.sha256(pixels).hexdigest()
                im=cv.imdecode(np.frombuffer(pixels,np.uint8),0)
                assert im.shape==(1440,2560) and im.std()>8
                crop=im[int(y)-18:int(y)+36,int(x)-58:int(x)+6]
                scores.append(round(float(cv.matchTemplate(crop,ref,cv.TM_CCOEFF_NORMED).max()),3))
            rank,a=next((r,v) for r,v in enumerate(answers,1) if v[:2]==[t,i])
            ok=x<=a[3]<=x+w and y<=a[4]<=y+h and a[-1]<=1000
            meta[t,i]=dict(tag=t,i=i,sec=sec,state='蓄力' if charge=='true' else '破绽' if weak=='true' else '交战',
                           boss=boss,ok=ok,rank=rank,point=a[3:5],match=scores,world=[s[1:6] for s in raw])
    assert len(hashes)==80 and len(set(hashes.values()))==80
    (out/'sha256.json').write_text(json.dumps(hashes,indent=2),'utf8')
    (out/'frames.json').write_text(json.dumps(list(meta.values()),ensure_ascii=False,indent=1),'utf8')
    for t in (99211,99212):
        rows=[m for (k,i),m in meta.items() if k==t]
        match=[v for m in rows for v in m['match']]
        print(t,sum(m['ok'] for m in rows),min(match),max(match))
    print('paired',sum(meta[99211,i]['world']==meta[99212,i]['world'] for i in range(1,21)))
    return meta

def publish():
    answers=json.loads((out/'blind.json').read_text()) if (out/'blind.json').exists() else blind()
    meta=evidence(answers)
    assert all(m['ok'] for m in meta.values()) and len(meta)==40
    assert all(meta[99211,i]['world']==meta[99212,i]['world'] for i in range(1,21))
    assert not any(r[5] for r in answers)
    for t in (99213,99214):
        log=gather(t)
        print(re.search(r'LOAD_END count=30 frames=480 .*',log)[0])
    checks=json.loads((out/'candidate-checks.json').read_bytes())
    assert len(checks)==23 and not any(checks.values())
    data=[{k:v for k,v in m.items() if k!='world'} for m in meta.values()]
    page="""<!doctype html><html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>首领头顶冠标 · 30 怪双源对照</title>
<style>
*{box-sizing:border-box}body{background:#0b1621;color:#ebf1f4;font:16px/1.7 system-ui;max-width:1600px;margin:auto;padding:3vw}
h1,h2{line-height:1.3}small,b,a{color:#80e1da}header,article{background:#122734;border:1px solid #264350;border-radius:16px;padding:1.3em}strong{color:#ffcb81}
section{display:grid;grid-template-columns:1fr 1fr;gap:1em}figure{margin:0;min-width:0}img{width:100%;display:block}figcaption{margin:12px 0}
.crop{aspect-ratio:620/350;overflow:hidden;position:relative;margin-top:6px}.crop img{width:412.903%;position:absolute}
button,select{cursor:pointer;border-radius:8px;border:1px solid #38777a;padding:.7em 1em;font:inherit;background:#153849;color:#edffff}
button:hover{background:#236276}nav{display:flex;gap:.5em;flex-wrap:wrap;align-items:center;margin:1em 0}
.scroll{overflow:auto}table{border-collapse:collapse;font-size:14px;width:100%;font-variant-numeric:tabular-nums;white-space:nowrap}td,th{text-align:left;border-bottom:1px solid #294250;padding:7px}th{background:#173142}tr.active{background:#1d4c53}
#test{position:fixed;inset:0;background:#07111a;z-index:2;align-content:center;text-align:center}
#test img{max-height:100vh;max-width:100vw;width:min(100vw,177.7778vh);margin:auto;cursor:crosshair}
@media(max-width:850px){section{grid-template-columns:1fr}}
</style>
<header><small>来自深渊　/　切片 C　/　2560 × 1440</small>
<h1>首领头顶加冠，能更快找到它吗？</h1>
<strong>Reject · 撤回冠标</strong>　图像定位 20/20 → 20/20，净增 0。原版 ≥18 或净增不足 3 即撤回。
<p>随机混排 40 张引擎图，算法按红色填充、长条暗边和三尖明暗定位。先提交预测点，再用头顶血条实测框判分。两版均靠长条命中，三尖分支没有触发。这组结果无法判断真人反应是否更快。</p>
<button id="play">开始真人盲认 · 40 张</button>　<span id="result">每图限时 1 秒，点击首领头顶血条。Esc 退出，成绩仅保留在本页。</span></header>
<nav><button id="prev">上一帧</button><select id="pick"></select><button id="next">下一帧</button><select id="source"><option value="e">引擎原帧</option><option value="w">独立窗口帧</option></select><span id="state"></span></nav>
<section id="pair"></section>
<p>上为整屏，下为同一原图的战区局部。点击打开 2K 原图。窗口采样有时间差，局部按引擎记录的首领血条中心裁取。</p>
<article><b>每版 20 帧 × 30 个存活实例</b>　8 帧蓄力、9 帧破绽、3 帧交战。两版每帧 30 个中心在视口内，30 根头顶条落框。首领缺条、重复条、条框交叠、冠标与预警文字框相交均为 0。模型之间仍可能相互遮盖。</article>
<h2>逐帧定位</h2><div class="scroll"><table><thead><tr><th>帧</th><th>秒</th><th>状态</th><th>原版混排序号 / 预测点</th><th>候选混排序号 / 预测点</th><th>原版 / 候选</th><th>候选冠标相关度 E / W</th></tr></thead><tbody></tbody></table></div>
<p>相关度是事后检查冠标是否画出。取候选第 1 帧冠标灰度模板，在已知血条左侧小范围匹配。它使用了位置真值，不参与盲测判分。</p>
<h2>性能与取证</h2><p>常规 bench 30.050 Hz / P95 49.74 ms。另在 30 怪含冠标场景结束采图后，连续 480 帧 30.065 Hz / P95 49.93 ms。频率为逻辑帧。两轮均三重静音，工作桌面 0 窗口，进程全部回收。</p>
<p id="proof"></p><p><a href="结论.md">一页结论</a>　<a href="blind.json">盲测原始输出</a>　<a href="frames.json">投影与判分</a>　<a href="candidate-checks.json">候选离线门禁</a>　<a href="sha256.json">图片摘要</a></p>
<div id="test" hidden></div>
<script>
const data=DATASET,$=s=>document.querySelector(s),by=(tag,i)=>data.find(v=>v.tag===tag&&v.i===i);
const file=(m,c='e')=>m.tag+'-'+c+m.i+'.png';
const desc=m=>m.rank+' / ('+m.point.join(', ')+')';
for(let i=1;i<=20;i++){
 let a=by(99211,i),b=by(99212,i);
 $('#pick').add(new Option('第 '+i+' 帧 · '+a.state,i));
 $('tbody').insertAdjacentHTML('beforeend','<tr><td><button data-i="'+i+'">'+i+'</button></td><td>'+a.sec+'</td><td>'+a.state+'</td><td>'+desc(a)+'</td><td>'+desc(b)+'</td><td>命中 / 命中</td><td>'+b.match.join(' / ')+'</td></tr>');
}
function show(i){
 i=(i+19)%20+1;$('#pick').value=i;$('#pair').innerHTML='';
 for(let tag of [99211,99212]){
  const m=by(tag,i),f=file(m,$('#source').value),[x,y,w,h]=m.boss;
  const title=tag===99211?'9804 原版':'C 候选 · 三尖冠';
  $('#pair').insertAdjacentHTML('beforeend','<figure><figcaption>'+title+'</figcaption><a href="'+f+'"><img alt="'+title+'" src="'+f+'"><div class="crop"><img alt="局部" src="'+f+'" style="left:'+((310-x-w/2)/6.2)+'%;top:'+((145-y-h/2)/3.5)+'%"></div></a></figure>');
 }
 $('#state').textContent=by(99211,i).sec+' s · 30 / 30 在视口内';
 document.querySelectorAll('tbody tr').forEach((r,j)=>r.classList.toggle('active',j+1===i));
}
$('#pick').onchange=$('#source').onchange=()=>show(+$('#pick').value);
$('#prev').onclick=()=>show(+$('#pick').value-1);$('#next').onclick=()=>show(+$('#pick').value+1);
$('tbody').onclick=e=>{if(e.target.dataset.i){show(+e.target.dataset.i);$('nav').scrollIntoView()}};
show(2);
['原版','候选','常规压测','含冠标压测'].forEach((s,j)=>{let t=99211+j;$('#proof').innerHTML+=s+' <a href="'+t+'.log">日志</a> <a href="'+t+'.session">隔离</a>　'});
const test=$('#test');let serial=0;
function stop(){serial++;test.hidden=true;test.replaceChildren()}
document.onkeydown=e=>{if(e.key==='Escape')stop()};
$('#play').onclick=()=>{
 const id=++serial,list=data.slice().sort((a,b)=>a.rank-b.rank),scores=[0,0];
 test.hidden=false;
 async function next(){
  if(id!==serial)return;
  if(!list.length){stop();$('#result').textContent='本次真人成绩　原版 '+scores[0]+'/20　候选 '+scores[1]+'/20';return}
  const m=list.shift(),img=new Image();img.src=file(m);
  test.textContent='＋';await Promise.all([img.decode(),new Promise(resolve=>setTimeout(resolve,380))]);
  if(id!==serial)return;
  test.replaceChildren(img);
  const timer=setTimeout(next,1000);
  img.onclick=e=>{clearTimeout(timer);const [x,y,w,h]=m.boss,X=e.offsetX*2560/img.clientWidth,Y=e.offsetY*1440/img.clientHeight;
   if(X>=x&&X<=x+w&&Y>=y&&Y<=y+h)scores[m.tag-99211]++;next()};
 }
 next();
};
</script></html>"""
    (out/'index.html').write_text(page.replace('DATASET',json.dumps(data,ensure_ascii=False)),'utf8')
if __name__=='__main__':
    publish()
