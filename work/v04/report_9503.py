"""Verify Native-9503 captures against the shipped Lua and asset digests."""
from private_run import captures
import json, shutil, re
from pathlib import Path
from PIL import Image, ImageStat
from hashlib import sha256

here=Path(__file__).resolve().parent
dest=here.parents[1]/'outputs/V0.15/验真/9503'
dest.mkdir(exist_ok=True,parents=True)
def collect(name,tag,folder=None):
    proof=json.loads((here/f'private/{tag}.json').read_bytes())
    src,=[p.parent for p in captures('p0_*/proof.json') if json.loads(p.read_bytes())==proof]
    out=dest/(folder or name)
    out.mkdir(exist_ok=True)
    assert 'workWindows=0 empty=True closed=True' in (src/'90.session').read_text()
    assert proof['release']=='9503' and proof['scene']==name+'_scene.lua'
    repo='custom/CustomImportRepo.local/resource.repository'
    def payload(manifest,root):
        assets=manifest['monsters'].copy()
        xml=(root/repo).read_bytes()
        assert assets.pop(repo)==sha256(xml).hexdigest()
        return assets,re.sub(rb'<CreationTime>\d+</CreationTime>',b'',xml)
    assert payload(proof,here/f'private/AbyssV015_{tag}')==payload(release,dest.parents[1]/'Y3-Abyss-V015/Native-9503/AbyssV015_9503')
    for key in ['source','textures','commit']:
        assert proof[key]==release[key],key
    assert proof['source']=={p.name:sha256(p.read_bytes()).hexdigest() for p in (here/'src').glob('*.lua')}
    for file in ['90.session','proof.json','window.csv']:
        shutil.copyfile(src/file,out/file)
    engine=src/'AbyssV02_90/maps/EntryMap/script/.log/lua_player01_test_account1.log'
    log=engine.read_text('utf8')
    assert 'ISOLATED_COMPLETE' in log and '[error]' not in log and 'FRAME_ERROR' not in log
    assert 'SCENERY cells=2821' in log and 'SHELF cells=1425' in log
    assert 'LIVING tick=60 nodes=14 fires=2 sparks=6 clouds=2' in log
    shutil.copyfile(engine,out/'engine.log')
    shots=re.findall(r'P0SHOT (\d+) ([\d.]+) (\d+) ([-\d.]+) ([-\d.]+) ([-\d.]+) ([-\d.]+) (\d+)',log)
    assert shots
    for i,shot in enumerate(shots,1):
        assert int(shot[0])==i and (shot[-1] in ('17','18') if name=='insert' and i==6 else shot[-1]=='42') and f'P0SIZE {i} 2560 1440' in log
        for letter in 'ew':
            f=src/f'{letter}{i}.png'
            with Image.open(f) as img:
                assert img.size==(2560,1440) and max(ImageStat.Stat(img).stddev)>10
            shutil.copyfile(f,out/f.name)
    print(name,src.name,len(shots))
    return src,log,shots


def pixels():
    import numpy as np
    def codes(f):
        a=np.asarray(Image.open(f).convert('RGB'),dtype=np.int32)
        return a[:,:,0]*65536+a[:,:,1]*256+a[:,:,2]
    old=dest.parent/'9502'
    grass=codes(old/'old/e4.png')
    palette=np.unique(grass[230:900,1250:1800])
    fixed={(210,86),(210,158),(1204,701)}
    rows={}
    for i in range(1,9):
        for side in 'ew':
            key=f'rim/{side}{i}.png'
            hits=np.isin(codes(dest/key),palette)
            for xy in fixed:hits[xy]=False
            rows[key]=int(hits.sum())
            assert not rows[key],key
    sample=int(np.isin(grass,palette).sum())
    assert sample>2500000
    (dest/'grass.json').write_text(json.dumps(dict(colors=len(palette),control=sample,fixed=sorted(fixed),matches=rows),indent=2))

def timings(log,folder='bench'):
    rows=[r for line in re.findall(r'COST ([0-9.,;]+)',log) for r in line.split(';')]
    assert len(rows)==480 and 'LOAD_END count=30 frames=480' in log
    (dest/folder/'cost.csv').write_text('interval_ms,decor_ms,defense_ms,pack_ms,spacing_ms\n'+'\n'.join(rows))
    dt=sorted(float(row.split(',')[0]) for row in rows)
    return [round(480000/sum(dt),3),round(sum(dt)/480,2),round(dt[455],2),round(dt[475],2),round(dt[-1],2)]

release=json.loads((dest.parents[1]/'Y3-Abyss-V015/Native-9503/build.json').read_bytes())
if __name__=='__main__':
    if not __debug__:
        raise RuntimeError('Assertions must be enabled')
    assert json.loads((dest/'启动复验/launch.json').read_bytes())['gmp']==release['gmp']
    for job,count in [('entity-pipeline',11),('y3-verify',28),('merge-gate',13)]:
        result=(dest/f'offline/{job}.log').read_text('utf16')
        assert f'Ran {count} tests' in result and result.strip().endswith('OK')
    assert 'TOTAL 348 runs, failed 0' in (dest/'offline/L1-legacy.log').read_text('utf8')
    assert not any(json.loads((dest/'offline/checks.json').read_bytes()).values())
    _,log,rim=collect('rim',9538)
    for shot,(x,y) in zip(rim,[(1,0),(0,1),(-1,0),(0,-1),(1,1),(-1,1),(-1,-1),(1,-1)],strict=True):
        assert tuple(map(float,shot[5:7]))==(x*3500,y*3500)
        assert f'RIM {shot[0]} edge=map_limit' in log
    pixels()
    _,log,shots=collect('insert',9537)
    assets=re.findall(r'INSERT step=\d via=\w+ base=(\d+) slots=([A-Z,-]+) unlocked=(\d+) bagG=(\d+) bagX=(\d+) bagC=(\d+)',log)
    assert len(set(a[0] for a in assets))==1
    assert [a[1:] for a in assets]==[('G,-,-','2','0','1','0'),('G,X,-','2','0','0','0'),('G,X,-','2','0','0','1'),('G,X,C','3','0','0','0'),('G,Z,C','3','0','1','0')]
    assert 'FOLLOW' in log and shots[-1][3:5]==shots[-1][5:7] and float(shots[-1][5])>2500
    _,log,shots=collect('natural',9539)
    assert 'ISOLATED_COMPLETE NATURAL win' in log and 'RALLY count=4' in log
    assert all('id='+k+' unit=' in log for k in ['sac','eel','boss'])
    labels=re.findall('NATURAL tag=shot[0-9]+-(.*?) t=',log)
    assert len(labels)==len(shots)
    names={'opening':'开局','ore':'富矿','slots3':'三槽','raid':'拦截','surge':'潮区','rally':'援军','expose':'破绽','result':'结算','boss-line':'冲撞','boss-circle':'吞潮','boss-fan':'唤群',**{f'wave{i}':f'第{i}波' for i in range(1,5)}}
    stats=timings(collect('bench',9536)[1])
    repeat=timings(collect('bench',9540,'repeat')[1],'repeat')
    print(labels,stats,repeat,release['gmp'])
    page=(here/'9503.html').read_text('utf8').replace('NATURAL_LABELS',json.dumps([names.get(v,v) for v in labels],ensure_ascii=False))
    page=page.replace('RESULTS',''.join(f'<td>{v}</td>' for v in stats))
    page=page.replace('REPEAT',''.join(f'<td>{v}</td>' for v in repeat))
    (dest/'index.html').write_text(page,encoding='utf8')
    shutil.copyfile(here/'验收9503.md',dest/'验收报告.md')
