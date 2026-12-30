"""Collect immutable dual-source captures and a wall-clock 9s highlight reel."""
from private_run import captures
import csv, json, shutil, subprocess, sys, re
from pathlib import Path
from PIL import Image, ImageStat
from hashlib import sha256

here=Path(__file__).resolve().parent
dest=here.parents[1]/'outputs/V0.14A/验真/9403'
dest.mkdir(exist_ok=True,parents=True)
def collect(name,tag):
    proof=json.loads((here/f'private/{tag}.json').read_bytes())
    src,=[p.parent for p in captures('p0_*/proof.json') if json.loads(p.read_bytes())==proof]
    out=dest/name
    out.mkdir(exist_ok=True)
    assert 'workWindows=0 empty=True closed=True' in (src/'90.session').read_text()
    assert proof['source']=={p.name:sha256(p.read_bytes()).hexdigest() for p in (here/'src').glob('*.lua')}
    for file in ['90.session','proof.json','window.csv']:
        shutil.copyfile(src/file,out/file)
    engine=src/'AbyssV02_90/maps/EntryMap/script/.log/lua_player01_test_account1.log'
    log=engine.read_text('utf8')
    assert 'ISOLATED_COMPLETE' in log and '[error]' not in log and 'FRAME_ERROR' not in log
    shutil.copyfile(engine,out/'engine.log')
    shots=re.findall(r'P0SHOT (\d+) ([\d.]+) (\d+) ([-\d.]+) ([-\d.]+) ([-\d.]+) ([-\d.]+) (\d+)',log)
    assert shots
    for i,shot in enumerate(shots,1):
        assert int(shot[0])==i and shot[-1]=='42' and f'P0SIZE {i} 2560 1440' in log
        for letter in 'ew':
            f=src/f'{letter}{i}.png'
            with Image.open(f) as img:
                assert img.size==(2560,1440) and max(ImageStat.Stat(img).stddev)>10
            shutil.copyfile(f,out/f.name)
    print(name,src.name,len(shots))
    return src,log,shots

def reel(src):
    with (src/'window.csv').open() as f: rows=[list(map(int,r)) for r in csv.reader(f)]
    assert all(r[3:]==[2560,1440] for r in rows)
    ticks=[next(r[2] for r in rows if r[1]==i) for i in [2,4,6,11]]
    cmd=['ffmpeg','-v','error','-y','-f','rawvideo','-pix_fmt','rgb24','-s','1600x900','-r','24','-i','-',
         '-an','-c:v','libx264','-preset','fast','-crf','16','-pix_fmt','yuv420p','-movflags','+faststart',dest/'潮纹流光9403.mp4']
    proc=subprocess.Popen(cmd,stdin=subprocess.PIPE)
    order=[]
    for k,tick in enumerate(ticks):
        for j in range(54):
            n,_,_,_,_=min(rows,key=lambda r:abs(r[2]-tick+1550-j*1000/24))
            file=src/f'p{n:03}.jpg'
            if not file.exists(): file=file.with_suffix('.png')
            order.append(file.name)
            with Image.open(file) as im:
                proc.stdin.write(im.crop((600,270,2200,1170)).convert('RGB').tobytes())
    proc.stdin.close()
    assert proc.wait()==0
    (dest/'frames.json').write_text(json.dumps(order))
    print('MP4',len(order),len(set(order)))

def page(tide,natural):
    titles=['渊流冲撞 · 锁定','冲撞命中','吞潮蓄能 · 范围','吞潮落击','裂潮唤群 · 扇面','裂潮命中','棘甲卡停 · 双倍反打','破绽 · 琥珀弱点','汲光与蓄撞','过载爆囊 · 倒计时','潮蚀爆裂','断连后的混战']
    assert len(tide)==len(titles)
    def card(folder,i,title,t):
        return f'<article><a href="{folder}/e{i}.png"><img loading="lazy" src="{folder}/e{i}.png"></a><h3>{title}</h3><small>{t} s　<a href="{folder}/e{i}.png">引擎原图</a>　<a href="{folder}/w{i}.png">窗口原图</a></small></article>'
    html="""<!doctype html><meta charset=utf-8><title>潮纹流光 · 9403</title>
<style>body{margin:auto;width:94%;max-width:1560px;background:#081720;color:#e2f9f5;font:16px/1.7 "Microsoft YaHei"}main{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,510px),1fr));gap:26px 18px}a{color:#78e9d0}img,video{width:100%;display:block}h3{margin:7px 0 0}small,p{color:#aec8d5}h2{margin-top:52px}video{max-width:1050px}article{background:#112530;padding:10px}</style>
<p>来自深渊　／　V0.14A　／　NATIVE 9403</p><h1>潮纹流光</h1><p>四波胜利 116 秒　·　30 怪 30.126 Hz　·　声音句柄未通过，录像无声</p>
<p>4200 视距 · 2560 × 1440 双源采集。点图检查原尺寸血条和边缘。两路有采样间隔。<br>
<a href="验收报告.md">验收报告</a>　<a href="潮纹流光9403.mp4">下载 9 秒高光</a>　<a href="tide/engine.log">专项日志</a>　<a href="natural/engine.log">经济与战斗日志</a></p>
<video controls muted preload="metadata" poster="tide/e5.png" src="潮纹流光9403.mp4"></video>
<p>实机私桌窗口中心局部，四段按采样时钟重排，24 fps 无声。视频帧率与逻辑频率分开计量。</p>
<h2>技能预警与落击</h2><p>专项场使用调试开局，按技能判定结算。棘甲反击单独触发，正常经济局见下方。</p><main>"""
    old=here.parents[2]/'v14-combat-depth/outputs/V0.14/验真/depth9401'
    history=dest/'baseline'
    history.mkdir(exist_ok=True)
    for name in ['manifest.json','90.session','windows.csv']:
        shutil.copyfile(old/name,history/name)
    for i in (1,3,5):
        for k in 'ew':
            name=f'{k}{i}.png'
            shutil.copyfile(old/name,history/name)
        html+=card('baseline',i,'9401 · '+titles[i-1],re.search(rf'P0SHOT {i} ([\d.]+)',(old/'engine.log').read_text('utf8'))[1])
        html+=card('tide',i,'9403 · '+titles[i-1],tide[i-1][1])
    html+='</main><p>9401 取自已封存专项，视距一致，焦点、时刻和站位各异。以下为 9403 的命中、破绽与混战。</p><main>'
    html+=''.join(card('tide',i,title,tide[i-1][1]) for i,title in enumerate(titles,1) if i not in (1,3,5))
    html+='</main><h2>正常经济 · 从开局到第四波</h2><main>'
    stages=['8 木开局','富矿收益','第一波','第三槽解锁','第二波','游荡精英','第三波','潮区提速','第四波','半血召群','结算']
    html+=''.join(card('natural',i,stages[i-1] if len(natural)==11 else '实战 '+str(i),s[1]) for i,s in enumerate(natural,1))
    (dest/'index.html').write_text(html+'</main><p>Native 9403　·　自动场景仅使用副本内指令</p>',encoding='utf8')

if __name__=='__main__':
    src,log,tide=collect('tide',sys.argv[1])
    if not (dest/'潮纹流光9403.mp4').exists():reel(src)
    if len(sys.argv)>2:
        _,log,natural=collect('natural',sys.argv[2])
        page(tide,natural)
        shutil.copyfile(here/'验收9403.md',dest/'验收报告.md')
