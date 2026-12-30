"""Run a fresh 9804 scene through the private desktop guard."""
from pathlib import Path
import sys, json, hashlib, subprocess, shutil, uuid, re
from scene_manifest import ALLOWED, SCENES, LIVE
from evidence import check_scene
here=Path(__file__).resolve().parent
from soundbank import ensure_bank
ensure_bank()
tag=sys.argv[1]
assert __debug__ and tag.isascii() and tag.isdigit()
vision=globals().get('owned_build',here/'private')/('runner'+tag)
def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()
proof=json.loads((vision.parent/f'{tag}.json').read_bytes())
src=vision.parent/(('AbyssV022_' if proof['release']=='10007' else 'AbyssV021_' if proof['release']=='10006' else 'AbyssV020_' if proof['release'] in ('10001','10002') else 'AbyssV019_' if proof['release']=='9901' else 'AbyssV018_')+tag)
assert proof['scene'] in ('plate_scene.lua','skins_scene.lua','range_scene.lua','visibility_scene.lua','steady_scene.lua','wide_scene.lua','high_scene.lua','fusion_scene.lua','tour_scene.lua','contrast_scene.lua','crowd_scene.lua','hit_scene.lua','drag_scene.lua','grid_scene.lua','home_scene.lua','model_scene.lua','relock_scene.lua','aggro_scene.lua','frontier_scene.lua','native_scene.lua','core_scene.lua','biomes_scene.lua','ecology_scene.lua','bench_scene.lua','pan_scene.lua','swing_scene.lua')
if proof['scene'] in LIVE:
    assert proof['frame_sha256']==digest(here/'private_frame.lua')
assert proof['scene_sha256']==digest(here/proof['scene'])
if proof.get('reference')=='10002':
    assert proof['scene']=='steady_scene.lua'
    base=here.parents[2]/'outputs/V0.20/Y3-Abyss-V020/Native-10002/build.json'
    assert proof['source']==json.loads(base.read_bytes())['source']
elif (proof['scene'],tag) in {('hit_scene.lua','99104'),('crowd_scene.lua','99211')}:
    from hit_reference import reference
    assert proof['source']=={n:hashlib.sha256(b).hexdigest() for n,b in reference().items()}
elif tag=='100042':
    assert proof['source']==json.loads((here.parents[2]/'outputs/V0.20/Y3-Abyss-V020/Native-10002/build.json').read_bytes())['source']
elif proof['release']=='9803':
    assert proof['scene']=='model_scene.lua'
    assert proof['source']==json.loads((here.parents[1]/'outputs/V0.18/Y3-Abyss-V018/Native-9803/build.json').read_bytes())['source']
else:
    import biome
    assert proof['source']=={k:hashlib.sha256(v).hexdigest() for k,v in biome.source({p.name:p.read_bytes() for p in (here/'src').glob('*.lua')}).items()}
assert all(not p.is_junction() and not p.is_symlink() for p in [src,*src.rglob('*')])
from private_run import private_run
with private_run() as (folder, evidence_dir):
    project=folder/'AbyssV02_90'
    shutil.copytree(src,project)
    assert all(digest(project/path)==sha for path,sha in (proof['textures'] | proof['monsters']).items())
    mp=project/'maps/EntryMap'
    assert proof['scripts']=={p.name:digest(p) for p in (mp/'script').glob('*.lua')}
    assert digest(next(mp.glob('*.gmp')))==proof['gmp']
    (folder/'proof.json').write_text(json.dumps(proof,indent=2))
    print(evidence_dir,flush=True)
    mode={'home_scene.lua':['--endurance'],'frontier_scene.lua':['--endurance'],'ecology_scene.lua':['--endurance'],'natural_scene.lua':['--endurance'],'stress_scene.lua':['--stress']}.get(proof['scene'],[])
    from idle_y3 import wait_idle
    vision.mkdir(exist_ok=True)
    for name in ['Private30.cs','Window.cs','Probe.csproj']:
        data=(here.parent/'y3-vision'/name).read_text('utf8')
        data=data.replace('Thread.Sleep(60);','Thread.Sleep(24);').replace('if((!stress || shots>observedShot)', 'if((!text.Contains("LOAD_BEGIN") || text.Contains("LOAD_END")) && (!stress || shots>observedShot)')
        data=data.replace('last=shot;','bool pair=shot!=last;last=shot;').replace('TickCount64+350','TickCount64+'+('50' if not mode else '440'))
        data=data.replace('bmp.Save(Path.Combine(folder,$"p{++samples:D3}.png"),System.Drawing.Imaging.ImageFormat.Png);','''samples++;
    if(pair)bmp.Save(Path.Combine(folder,$"p{samples:D3}.png"),System.Drawing.Imaging.ImageFormat.Png);
    else bmp.Save(Path.Combine(folder,$"p{samples:D3}.jpg"),System.Drawing.Imaging.ImageFormat.Jpeg);''')
        from mix_guard import instrument
        from silent_guard import silent
        data=silent(name,instrument(vision,name,data,True))
        if proof['scene'] in ('plate_scene.lua','skins_scene.lua','range_scene.lua','visibility_scene.lua','steady_scene.lua'):
            data=data.replace('TotalSeconds<11.4','TotalSeconds<17.5' if proof['scene']!='steady_scene.lua' else 'TotalSeconds<14.5')
            data=data.replace('movie.Frame(client);','{ movie.Frame(client); if(shots>observedShot)Window.Poll(client,shots,c.right,c.bottom); }')
        if proof['scene']=='fusion_scene.lua': data=data.replace('TotalSeconds<11.4','TotalSeconds<17.4')
        if proof['scene']=='tour_scene.lua': data=data.replace('TotalSeconds<11.4','TotalSeconds<14.2')
        if proof['scene']=='hit_scene.lua' and name=='Private30.cs':
            phase=int(sys.argv[2])
            assert phase in (1,2,3)
            data=data.replace('release@true,lua_abyss_silent@1,',f'release@true,lua_abyss_silent@1,lua_hit_phase@{phase},')
        (vision/name).write_text(data,encoding='utf8')
    subprocess.run(['dotnet','build',vision/'Probe.csproj','-c','Release','-o',vision/'bin/app','-p:NuGetAudit=false'],check=True)
    shutil.copytree(here/'samples',folder/'samples')
    wait_idle()
    cmd=['dotnet',vision/'bin/app/Probe.dll',folder,proof['gmp'].upper(),*mode]
    subprocess.run(cmd,check=True)
    s=(folder/'90.session').read_text()
    assert 'workWindows=0 empty=True closed=True' in s and 'input=internal-scene-only' in s
    log=(mp/'script/.log/lua_player01_test_account1.log').read_text(encoding='utf8')
    assert 'AUDIO_OFF' in log and '[CombatSound]' not in log and 'PCM silent state=played' in s
    assert 'ISOLATED_COMPLETE' in log and 'FRAME_ERROR' not in log
    if proof['scene'].removesuffix('_scene.lua') in SCENES:
        assert '[error]' not in log and 'stack traceback' not in log
        if proof['scene']=='plate_scene.lua':
            assert 'ISOLATED_COMPLETE PLATE' in log and log.count('] TRACK ')==24 and log.count('] PLATE ')==9
        elif proof['scene']=='skins_scene.lua':
            assert 'ISOLATED_COMPLETE SKINS' in log and log.count('] SKIN ')==6
        elif proof['scene']=='range_scene.lua':
            assert 'ISOLATED_COMPLETE RANGE' in log and log.count('] RANGE ')==62
        elif proof['scene']=='visibility_scene.lua':
            assert 'ISOLATED_COMPLETE VISIBILITY' in log and log.count('WITNESS ')==4
        elif proof['scene'] =='steady_scene.lua':
            assert 'ISOLATED_COMPLETE ANCHOR' in log
        elif proof['scene']=='wide_scene.lua':
            assert 'ISOLATED_COMPLETE WIDE' in log and log.count('MAX_EYE shot=')==9
        elif proof['scene']=='fusion_scene.lua':
            assert 'ISOLATED_COMPLETE FUSION' in log and log.count('FUSION_NODE shot=')==15
        elif proof['scene']=='tour_scene.lua':
            assert 'ISOLATED_COMPLETE TOUR' in log and 'FOOT 13' in log and 'LIVING_END' in log
        elif proof['scene']=='contrast_scene.lua':
            assert 'ISOLATED_COMPLETE CONTRAST' in log
        elif proof['scene']=='crowd_scene.lua':
            assert 'ISOLATED_COMPLETE CROWD' in log and log.count('alive=30 onscreen=30')==20
        elif proof['scene']=='hit_scene.lua':
            assert 'ISOLATED_COMPLETE HIT' in log and log.count(f'phase={phase}\n')>=7
        elif proof['scene']=='native_scene.lua':
            assert 'ISOLATED_COMPLETE NATIVE' in log
        elif proof['scene']=='core_scene.lua':
            assert 'ISOLATED_COMPLETE CORE' in log
            assert 'cancel-before' in log and re.search(r'cancel-after .*phase=CANCELLED .*enemy=210.0',log)
            assert re.search(r'second-before .*phase=WINDUP .*enemy=210.0',log)
            assert float(re.search(r'second-after .*enemy=([\d.]+)',log)[1])<210
            assert 'HERO_IMPACT seq=1 ' not in log and 'HERO_IMPACT seq=2' in log
            near,side,end=map(float,re.search(r'CORE ROUTE min=([\d.]+) side=([\d.]+) endGap=([\d.]+)',log).groups())
            assert near>110 and side>110 and end<40 and 'gather=true' in log
            locks=re.findall(r'CORE LOCK .*?drift=([\d.]+) turn=([\d.]+).*?hp=([\d.]+)',log)
            assert len(locks)>=10 and all(float(d)==float(a)==0 and float(h)==320 for d,a,h in locks)
            assert 'MELEE_MISS' in log and 'CORE END stage=lose marks=41' in log
            assert float(re.search(r'CORE CHASE .*?moved=([\d.]+)',log)[1])>30
        elif proof['scene']=='biomes_scene.lua':
            assert 'ISOLATED_COMPLETE BIOMES' in log
        elif proof['scene']=='pan_scene.lua':
            assert 'ISOLATED_COMPLETE PAN' in log
        elif proof['scene']=='swing_scene.lua':
            assert 'ISOLATED_COMPLETE SWING' in log
            assert 'RESUME drift=0.000' in log and 'FINAL stage=lose marks=41' in log
            assert 'MELEE_PEAK' in log and 'seq=2' in log
        elif proof['scene']=='home_scene.lua':
            assert 'ISOLATED_COMPLETE HOME' in log
        elif proof['scene']=='drag_scene.lua':
            assert 'ISOLATED_COMPLETE DRAG' in log
        elif proof['scene']=='grid_scene.lua':
            assert 'ISOLATED_COMPLETE GRID' in log
        elif proof['scene']=='model_scene.lua':
            assert 'ISOLATED_COMPLETE MODEL' in log
        elif proof['scene']=='relock_scene.lua':
            assert 'ISOLATED_COMPLETE RELOCK' in log
        elif proof['scene']=='aggro_scene.lua':
            assert 'ISOLATED_COMPLETE AGGRO' in log
        elif proof['scene']=='frontier_scene.lua':
            assert 'ISOLATED_COMPLETE FRONTIER' in log and 'BREACH done=3' in log
        elif proof['scene']=='ecology_scene.lua':
            assert re.search(r'ISOLATED_COMPLETE ECO \d+ win',log) and 'result=win' in log
            assert re.findall(r'READY round=\d+ .*?ecology=(\d+)',log)==['72','17']
            assert all(f'HABITAT seed={seed} group=7' in log for seed in (72,17))
            assert 'ALERT group=' in log and 'HAND +2' in log and 'OUTPOST kit=疾锋+过载' in log
            assert 'LOOT kind=sac O=1' in log and re.search(r'LOOT kind=eel .*?L=1',log)
            hits=re.findall(r'CHAIN group=(\d+) target=(\d+) kind=(\w+) hp=([\d.]+)->([\d.]+) push=([\d.]+)',log)
            assert any(a!=b and float(x)>float(y) and float(z)>0 for a,b,k,x,y,z in hits)
            assert any(k=='ram' and float(x)>float(y) for a,b,k,x,y,z in hits)
        else:
            assert 29<=float(re.search(r'LOAD_END count=30 frames=480 hz=([\d.]+)',log)[1])<=31
            assert 'LOAD_END count=30' in log and 'ISOLATED_COMPLETE TIDE' in log
    screens=Path('E:/y3/games/2.0/game/LocalData/mcp_screenshots')
    if proof['scene']=='socket_scene.lua':
        assert 'HOTZONES actions=4 inventory=6 petals=6 world=pass' in log
    # The private guard stores the ordinal of the last screenshot request, not its filename.
    shots=[int(line.split('P0SHOT ')[1].split()[0]) for line in log.splitlines() if 'P0SHOT ' in line]
    scene=proof['scene'].removesuffix('_scene.lua')
    count=SCENES.get(scene,10 if scene=='socket' else 9)
    if scene=='ecology': count=int(re.search(r'ISOLATED_COMPLETE ECO (\d+)',log)[1])
    elif count is None:
        count=int(re.search(r'ISOLATED_COMPLETE NATURAL win (\d+)',log)[1])
    assert sorted(shots)==list(range(1,count+1))
    samples=(folder/'window.csv').read_text().splitlines()
    for i in range(1,count+1):
        assert f'P0SIZE {i} 2560 1440' in log
        shutil.copyfile(screens/f"{proof['prefix']}{i:04d}.png",folder/f'e{i}.png')
        from PIL import Image
        with Image.open(folder/f'e{i}.png') as img:
            img.load()
            assert img.size==(2560,1440)
        sample=next(x.split(',')[0] for x in samples if x.split(',')[1]==str(shots.index(i)+1))
        shutil.copyfile(folder/f'p{int(sample):03d}.png',folder/f'w{i}.png')

print("CAPTURE_ID=" + folder.name, flush=True)
