"""Run a single fresh V0.13 private scene through the existing dual-source guard."""
from pathlib import Path
import sys, json, hashlib, subprocess, shutil, uuid, re
from scene_manifest import ALLOWED, SCENES, LIVE
from evidence import check_scene
here=Path(__file__).resolve().parent
tag=sys.argv[1]
assert __debug__ and tag.isascii() and tag.isdigit()
root=Path(sys.argv[2]).resolve()
vision=root/'work/y3-vision'
def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()
proof=json.loads((here/'private'/f'{tag}.json').read_bytes())
src=here/'private'/('AbyssV013_'+tag)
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
    subprocess.run(['dotnet',vision/'bin/app/Probe.dll',folder,proof['gmp'].upper(),*mode],check=True)
    s=(folder/'90.session').read_text()
    assert 'workWindows=0 empty=True closed=True' in s and 'input=internal-scene-only' in s
    log=(mp/'script/.log/lua_player01_test_account1.log').read_text(encoding='utf8')
    assert 'ISOLATED_COMPLETE' in log and 'FRAME_ERROR' not in log
    if proof['scene'].removesuffix('_scene.lua') in SCENES:
        check_scene(proof,log)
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
        sample=next(x.split(',')[0] for x in samples if x.split(',')[1]==str(shots.index(i)+1))
        shutil.copyfile(folder/f'p{int(sample):03d}.png',folder/f'w{i}.png')
