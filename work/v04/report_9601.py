"""Verify Native-9601 captures against the shipped Lua and asset digests."""
from private_run import captures
import json, shutil, re
from pathlib import Path
from PIL import Image, ImageStat
from hashlib import sha256

here=Path(__file__).resolve().parent
dest=here.parents[1]/'outputs/V0.16/验真/9601'
dest.mkdir(exist_ok=True,parents=True)
def collect(name,tag,folder=None):
    proof=json.loads((here/f'private/{tag}.json').read_bytes())
    src,=[p.parent for p in captures('p0_*/proof.json') if json.loads(p.read_bytes())==proof]
    out=dest/(folder or name)
    out.mkdir(exist_ok=True)
    assert 'workWindows=0 empty=True closed=True' in (src/'90.session').read_text()
    assert proof['release']=='9601' and proof['scene']==name+'_scene.lua'
    repo='custom/CustomImportRepo.local/resource.repository'
    def payload(manifest,root):
        assets=manifest['monsters'].copy()
        xml=(root/repo).read_bytes()
        assert assets.pop(repo)==sha256(xml).hexdigest()
        return assets,re.sub(rb'<CreationTime>\d+</CreationTime>',b'',xml)
    assert payload(proof,here/f'private/AbyssV016_{tag}')==payload(release,dest.parents[1]/'Y3-Abyss-V016/Native-9601/AbyssV016_9601')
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


def timings(log,folder='bench'):
    rows=[r for line in re.findall(r'COST ([0-9.,;]+)',log) for r in line.split(';')]
    assert len(rows)==480 and 'LOAD_END count=30 frames=480' in log
    (dest/folder/'cost.csv').write_text('interval_ms,decor_ms,defense_ms,pack_ms,spacing_ms\n'+'\n'.join(rows))
    dt=sorted(float(row.split(',')[0]) for row in rows)
    return [round(480000/sum(dt),3),round(sum(dt)/480,2),round(dt[455],2),round(dt[475],2),round(dt[-1],2)]

release=json.loads((dest.parents[1]/'Y3-Abyss-V016/Native-9601/build.json').read_bytes())
def baseline():
    src=here/'private/p0_740ba43278f049c39d88592607caedf6'
    proof=json.loads((src/'proof.json').read_bytes())
    assert proof['commit']=='23c41364610b4a8165b963fad881cc70e8e6392f'
    assert 'workWindows=0 empty=True closed=True' in (src/'90.session').read_text()
    out=dest/'before'
    out.mkdir(exist_ok=True)
    for name in ['e1.png','w1.png','90.session','proof.json']:
        shutil.copyfile(src/name,out/name)
    shutil.copyfile(src/'AbyssV02_90/maps/EntryMap/script/.log/lua_player01_test_account1.log',out/'engine.log')
    return timings((out/'engine.log').read_text('utf8'),'before')

def report():
    from collections import Counter
    assert __debug__
    assert not any(json.loads((dest/'offline/checks.json').read_bytes()).values())
    assert 'TOTAL 348 runs, failed 0' in (dest/'offline/L1-legacy.log').read_text('utf8')
    for group,n in [('entity-pipeline',11),('merge-gate',13),('y3-verify',28)]:
        assert f'Ran {n} tests' in (dest/f'offline/{group}.log').read_text('utf8')
    src,log,_=collect('sound',9640)
    assert log.count('handle=nil')==44 and log.count('result=nil')==4
    assert log.count('SOUNDKEY id=')==12 and 'gamechannel=2 gain=3' in log
    shutil.copyfile(src/'meter.json',dest/'sound/meter.json')
    assert any(s['state']==1 for s in json.loads((src/'meter.json').read_bytes()))
    _,log,_=collect('insert',9641)
    assert 'slots=O,L,-' in log and 'slots=O,L,C' in log
    _,log,_=collect('tide',9642)
    assert 'camera=13 alive=30' in log
    src,log,shots=collect('natural',9643)
    assert 'ISOLATED_COMPLETE NATURAL win' in log and 'RALLY count=4' in log
    cues,=(src/'AbyssV02_90/maps/EntryMap/script').glob('abyss_mix_*.txt')
    shutil.copyfile(cues,dest/'natural/events.txt')
    counts=Counter(cues.read_text().splitlines())
    assert all(counts[k] for k in 'camp shot wood build hurt death ram blast burst charge'.split())
    mixed=(here/'private/live_mix.log').read_text('utf16')
    assert 'state=played' in mixed and src.name in mixed
    (dest/'natural/mix.log').write_text(mixed,'utf8')
    for icon in ('meme_overload','meme_siphon'):
        png=here/'private/tide_art'/(icon+'.png')
        with Image.open(png) as image:
            assert image.mode=='RGBA' and image.size==(64,64) and image.getchannel('A').getextrema()==(0,255)
        shutil.copyfile(png,dest/'insert'/png.name)
    frames=re.findall('NATURAL tag=shot[0-9]+-(.*?) t=',log)
    assert len(frames)==len(shots)
    names={'opening':'开局','ore':'富矿','slots3':'解锁第三槽','raid':'拦截','surge':'潮区','rally':'援军','expose':'破绽','result':'结算','boss-line':'首领冲撞','boss-circle':'吞潮','boss-fan':'扇形大招',**{f'wave{i}':f'第{i}波' for i in range(1,5)}}
    rows=[baseline()]
    for tag,folder in [(9647,'bench'),(9645,'repeat')]:
        src,body,_=collect('bench',tag,folder)
        assert 'PCM silent state=played' in (src/'90.session').read_text()
        rows.append(timings(body,folder))
    assert json.loads((dest/'启动复验/launch.json').read_bytes())['gmp']==release['gmp']
    page=(here/'9601.html').read_text('utf8')
    page=page.replace('NATURAL_LABELS',json.dumps([names.get(v,v) for v in frames],ensure_ascii=False))
    page=page.replace('SAMPLES',json.dumps(rows)).replace('DIGEST',release['gmp'])
    (dest/'index.html').write_text(page,'utf8')
    shutil.copyfile(here/'验收9601.md',dest/'验收报告.md')
    print(frames,counts,rows,release['gmp'])

if __name__=='__main__':
    report()
