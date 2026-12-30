"""Collect immutable dual-source captures and a wall-clock 10s highlight reel."""
from private_run import captures
import csv, json, shutil, subprocess, sys, re
from pathlib import Path
from PIL import Image, ImageStat
from hashlib import sha256

here=Path(__file__).resolve().parent
dest=here.parents[1]/'outputs/V0.15/验真/9502'
dest.mkdir(exist_ok=True,parents=True)
def collect(name,tag):
    proof=json.loads((here/f'private/{tag}.json').read_bytes())
    src,=[p.parent for p in captures('p0_*/proof.json') if json.loads(p.read_bytes())==proof]
    out=dest/name
    out.mkdir(exist_ok=True)
    assert 'workWindows=0 empty=True closed=True' in (src/'90.session').read_text()
    if name not in ('before','old'): assert proof['source']=={p.name:sha256(p.read_bytes()).hexdigest() for p in (here/'src').glob('*.lua')}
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
         '-an','-c:v','libx264','-preset','fast','-crf','16','-pix_fmt','yuv420p','-movflags','+faststart',dest/'深渊完全体9502.mp4']
    proc=subprocess.Popen(cmd,stdin=subprocess.PIPE)
    order=[]
    for k,tick in enumerate(ticks):
        for j in range(60):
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


def pixels():
    import numpy as np
    def codes(f):
        a=np.asarray(Image.open(f).convert('RGB'),dtype=np.int32)
        return a[:,:,0]*65536+a[:,:,1]*256+a[:,:,2]
    grass=codes(dest/'old/e4.png')
    palette=np.unique(grass[230:900,1250:1800])
    # Remove only invariant HUD matches (two portrait pixels, one bottom-bar pixel).
    fixed={(210,86),(210,158),(1204,701)}
    rows={}
    for name in ['old','rim']:
        for i in range(1,9):
            for side in 'ew':
                key=f'{name}/{side}{i}.png'
                hits=np.isin(codes(dest/key),palette)
                for xy in fixed:hits[xy]=False
                rows[key]=int(hits.sum())
                if name=='rim':assert not rows[key],key
    assert rows['old/e4.png']>2500000
    (dest/'grass.json').write_text(json.dumps(dict(colors=len(palette),fixed=sorted(fixed),matches=rows),indent=2))

def costs(name,log):
    rows=[r for line in re.findall(r'COST ([0-9.,;]+)',log) for r in line.split(';')]
    assert len(rows)==480 and 'LOAD_END count=30 frames=480' in log
    (dest/name/'cost.csv').write_text('interval_ms,decor_ms,defense_ms,pack_ms,spacing_ms\n'+'\n'.join(rows))
    return re.search(r'LOAD_END count=30 frames=480 (.*)',log)[1]

if __name__=='__main__':
    if 'movie' in sys.argv:
        reel(collect('tide',9519)[0])
    else:
        _,_,old=collect('old',9512)
        _,_,rim=collect('rim',9522)
        for shot,(x,y) in zip(rim,[(1,0),(0,1),(-1,0),(0,-1),(1,1),(-1,1),(-1,-1),(1,-1)],strict=True):
            assert tuple(map(float,shot[5:7]))==(x*850,y*850)
        pixels()
        _,log,shots=collect('natural',9521)
        assert 'ISOLATED_COMPLETE NATURAL win' in log and 'RALLY count=4' in log
        assert all('id='+k+' unit=' in log for k in ['sac','eel','boss'])
        _,tide,_=collect('tide',9519)
        assert all(s in tide for s in ['strike=line damage=94','strike=circle damage=110','strike=fan damage=94','strike=line damage=0','counter damage=48 base=24'])
        for name,tag in [('before',9514),('after',9520)]:
            print(name,costs(name,collect(name,tag)[1]))
        print(re.findall('NATURAL tag=shot[0-9]+-(.*?) t=',log))

        labels=re.findall('NATURAL tag=shot[0-9]+-(.*?) t=',log)
        assert len(labels)==len(shots)
        names={'opening':'开局','ore':'富矿','slots3':'三槽','raid':'拦截','surge':'潮区','rally':'援军','expose':'破绽','result':'结算','boss-line':'冲撞','boss-circle':'吞潮','boss-fan':'唤群',**{f'wave{i}':f'第{i}波' for i in range(1,5)}}
        page=(here/'9502.html').read_text('utf8').replace('NATURAL_LABELS',json.dumps([names.get(v,v) for v in labels],ensure_ascii=False))
        (dest/'index.html').write_text(page,encoding='utf8')
        shutil.copyfile(here/'验收9502.md',dest/'验收报告.md')

    if 'continuous' in sys.argv:
        src,_,_=collect('living',9523)
        with (src/'living.csv').open() as f:
            frames=[(int(i),float(ms)) for i,ms in csv.reader(f)]
        assert frames[-1][1]-frames[0][1]>=10000
        shutil.copyfile(src/'living.csv',dest/'living/living.csv')
        cmd=['ffmpeg','-loglevel','error','-y','-f','rawvideo','-pix_fmt','bgra','-s','2560x1440','-r','30','-i','-','-an','-c:v','libx264','-threads','6','-preset','veryfast','-crf','16','-pix_fmt','yuv420p','-movflags','+faststart',dest/'9502实机连续10秒.mp4']
        size=2560*1440*4
        order=[]
        with (src/'living.bgra').open('rb') as raw,subprocess.Popen(cmd,stdin=subprocess.PIPE) as proc:
            for i in range(300):
                index=min(frames,key=lambda x:abs(x[1]-frames[0][1]-i*1000/30))[0]
                order.append(index)
                raw.seek(index*size)
                frame=raw.read(size)
                assert len(frame)==size
                proc.stdin.write(frame)
            proc.stdin.close()
            assert proc.wait()==0
        (dest/'living/order.json').write_text(json.dumps(order))
        print('continuous',len(frames),len(set(order)))
