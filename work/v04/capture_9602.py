"""Run a fresh 9602 scene through the private desktop guard."""
from pathlib import Path
import sys, json, hashlib, subprocess, shutil, uuid, re
from scene_manifest import ALLOWED, SCENES, LIVE
from evidence import check_scene
here=Path(__file__).resolve().parent
from soundbank import ensure_bank
ensure_bank()
tag=sys.argv[1]
assert __debug__ and tag.isascii() and tag.isdigit()
vision=here/'private'/('runner'+tag)
def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()
proof=json.loads((here/'private'/f'{tag}.json').read_bytes())
src=here/'private'/('AbyssV016_'+tag)
assert proof['scene'] in ALLOWED
if proof['scene'] in LIVE:
    assert proof['frame_sha256']==digest(here/'private_frame.lua')
assert proof['scene_sha256']==digest(here/proof['scene'])
assert proof['source']=={p.name:digest(p) for p in (here/'src').glob('*.lua')}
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
    mode={'natural_scene.lua':['--endurance'],'stress_scene.lua':['--stress']}.get(proof['scene'],[])
    from idle_y3 import wait_idle
    vision.mkdir(exist_ok=True)
    for name in ['Private30.cs','Window.cs','Probe.csproj']:
        data=(here.parent/'y3-vision'/name).read_text('utf8')
        data=data.replace('Thread.Sleep(60);','Thread.Sleep(24);').replace('if((!stress || shots>observedShot)', 'if((!text.Contains("LOAD_BEGIN") || text.Contains("LOAD_END")) && (!stress || shots>observedShot)')
        data=data.replace('last=shot;','bool pair=shot!=last;last=shot;').replace('TickCount64+350','TickCount64+'+('50' if not mode else '440'))
        data=data.replace('bmp.Save(Path.Combine(folder,$"p{++samples:D3}.png"),System.Drawing.Imaging.ImageFormat.Png);','''samples++;
    if(pair)bmp.Save(Path.Combine(folder,$"p{samples:D3}.png"),System.Drawing.Imaging.ImageFormat.Png);
    else bmp.Save(Path.Combine(folder,$"p{samples:D3}.jpg"),System.Drawing.Imaging.ImageFormat.Jpeg);''')
        if proof['scene']=='sound_scene.lua' and name=='Private30.cs':
            assert 'GameAPI.set_battle_music_volume(explorer.player.handle,0)' in (mp/'script/main.lua').read_text('utf8')
            data=data.replace(' -nosound --dx11',' --dx11')
        if proof['scene'] in ('bench_scene.lua','natural_scene.lua'):
            from mix_guard import instrument
            data=instrument(vision,name,data,True)
        if proof['scene']=='natural_scene.lua':
            data=data.replace('lua_abyss_quit@'+'a'*32,'lua_abyss_quit@'+'b'*32)
            data=data.replace('text.Contains("LIVING_BEGIN") && !text.Contains("LIVING_END")','text.Contains("P0SHOT 9 ") && shots==observedShot')
            data=data.replace('TotalSeconds<11.4','TotalSeconds<22').replace('clock.Elapsed.TotalMilliseconds','Environment.TickCount64')
            if name=='Probe.csproj':
                mix=vision/'CampMix.cs'
                source=mix.read_text('utf8').replace('            while(!stop && !File.Exists(path))',r"""
            using var raw=new BinaryWriter(File.Create(Path.Combine(Path.GetDirectoryName(path),"live.pcm")));
            using var marks=new StreamWriter(Path.Combine(Path.GetDirectoryName(path),"marks.csv"));
            while(!stop && !File.Exists(path))""").replace('Cue(key);key="";','marks.WriteLine($"{Environment.TickCount64},{Blocks},{key}");Cue(key);key="";').replace('if(silent) Array.Clear',"""marks.WriteLine($"{Environment.TickCount64},{Blocks},pcm");
                    raw.Write(MemoryMarshal.AsBytes(pcm.AsSpan()));
                    if(silent) Array.Clear""")
                mix.write_text(source,'utf8')
        (vision/name).write_text(data,encoding='utf8')
    subprocess.run(['dotnet','build',vision/'Probe.csproj','-c','Release','-o',vision/'bin/app','-p:NuGetAudit=false'],check=True)
    shutil.copytree(here/'samples',folder/'samples')
    wait_idle()
    cmd=['dotnet',vision/'bin/app/Probe.dll',folder,proof['gmp'].upper(),*mode]
    if proof['scene']=='sound_scene.lua':
        from sound_meter import observe
        with subprocess.Popen(cmd) as guard:
            observe(folder,guard)
            assert guard.wait()==0
    else:
        subprocess.run(cmd,check=True)
    s=(folder/'90.session').read_text()
    assert 'workWindows=0 empty=True closed=True' in s and 'input=internal-scene-only' in s
    log=(mp/'script/.log/lua_player01_test_account1.log').read_text(encoding='utf8')
    assert 'ISOLATED_COMPLETE' in log and 'FRAME_ERROR' not in log
    if proof['scene'].removesuffix('_scene.lua') in SCENES:
        assert '[error]' not in log and 'stack traceback' not in log
        if proof['scene']=='natural_scene.lua':
            assert 'ISOLATED_COMPLETE NATURAL win' in log and log.count('READY round=')==1
            assert re.findall(r'NATURAL tag=phase t=[\d.]+ stage=(\w+) wave=(\d+)',log)==[('prep','1'),('fight','1'),('rest','2'),('fight','2'),('rest','3'),('fight','3'),('rest','4'),('fight','4'),('win','4')]
            assert 'NATURAL_LEDGER opening=8' in log and 'RALLY count=4' in log
        elif proof['scene']=='sound_scene.lua':
            assert 'ISOLATED_COMPLETE SOUND' in log and 'SOUNDPROBE channel=0 bg=0' in log
        elif proof['scene'] in ('tide_scene.lua','bench_scene.lua'):
            assert 'LOAD_END count=30' in log and 'ISOLATED_COMPLETE TIDE' in log
        else:
            if proof['scene']=='insert_scene.lua':
                assert 'ISOLATED_COMPLETE INSERT' in log and 'slots=O,L,-' in log and 'slots=O,L,C' in log
            elif proof['scene']=='rim_scene.lua':
                assert 'ISOLATED_COMPLETE RIM' in log
            else: check_scene(proof,log)
    else:
        assert 'ISOLATED_COMPLETE F8' in log
    if proof['scene']=='native_probe.lua':
        assert 'NATIVE_DONE' in log
        sys.exit(0)
    if proof.get('queue'):
        # A complete capture alone cannot prove that a front seat was vacated and reclaimed.
        death, = [line.split()[-1] for line in log.splitlines() if 'VACATE ' in line]
        def snapshot(line):
            return {row[0]:row[5:8] for row in
                    (actor.split(',') for actor in line.split('TRACK 3 ')[1].split()[3:])}
        frames=[snapshot(line) for line in log.splitlines() if 'TRACK 3 ' in line]
        before,after=frames[599],frames[-1]
        assert len(before)==9 and len(after)==8 and death not in after and before[death][0]=='F'
        reserve, = [uid for uid in after if before[uid][0]=='W' and after[uid]==before[death]]
        assert any(line.split()[-2]==reserve and float(line.split()[-3])>20
                   for line in log.splitlines() if 'CONTACT 3 ' in line)
    if proof['scene']=='visual.lua':
        token='a'*32
        assert (mp/'script'/f'abyss_quit_{token}.txt').read_text()==token
    screens=Path('E:/y3/games/2.0/game/LocalData/mcp_screenshots')
    if proof['scene']=='socket_scene.lua':
        assert 'HOTZONES actions=4 inventory=6 petals=6 world=pass' in log
    # The private guard stores the ordinal of the last screenshot request, not its filename.
    shots=[int(line.split('P0SHOT ')[1].split()[0]) for line in log.splitlines() if 'P0SHOT ' in line]
    scene=proof['scene'].removesuffix('_scene.lua')
    count=SCENES.get(scene,10 if scene=='socket' else 9)
    if count is None:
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
