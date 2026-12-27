"""Run a single fresh V0.12 private scene through the existing dual-source guard."""
from pathlib import Path
import sys, json, hashlib, subprocess, shutil, uuid, re
from evidence import SCENES
here=Path(__file__).resolve().parent
tag=sys.argv[1]
assert __debug__ and tag.isascii() and tag.isdigit()
root=Path(sys.argv[2]).resolve()
vision=root/'work/y3-vision'
def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()
proof=json.loads((here/'private'/f'{tag}.json').read_bytes())
src=here/'private'/('AbyssV012_'+tag)
assert proof['scene'] in ('loop_scene.lua','stress_scene.lua','world_scene.lua','interaction_scene.lua','natural_scene.lua','contact_scene.lua','visual.lua','feedback.lua','socket_scene.lua','native_probe.lua','siege_probe.lua')
assert proof['scene_sha256']==digest(here/proof['scene'])
assert proof['source']=={p.name:digest(p) for p in (here/'src').glob('*.lua')}
assert all(not p.is_junction() and not p.is_symlink() for p in [src,*src.rglob('*')])
folder=here/'private'/('p0_'+uuid.uuid4().hex)
project=folder/'AbyssV02_90'
shutil.copytree(src,project)
assert all(digest(project/path)==sha for path,sha in (proof['textures'] | proof['monsters']).items())
mp=project/'maps/EntryMap'
assert proof['scripts']=={p.name:digest(p) for p in (mp/'script').glob('*.lua')}
assert digest(next(mp.glob('*.gmp')))==proof['gmp']
(folder/'proof.json').write_text(json.dumps(proof,indent=2))
print(folder,flush=True)
mode={'natural_scene.lua':['--endurance'],'stress_scene.lua':['--stress']}.get(proof['scene'],[])
subprocess.run(['dotnet',vision/'bin/app/Probe.dll',folder,proof['gmp'].upper(),*mode],check=True)
s=(folder/'90.session').read_text()
assert 'workWindows=0 empty=True closed=True' in s and 'input=internal-scene-only' in s
log=(mp/'script/.log/lua_player01_test_account1.log').read_text(encoding='utf8')
assert 'ISOLATED_COMPLETE' in log and 'FRAME_ERROR' not in log
if proof['scene']=='natural_scene.lua':
    assert 'ISOLATED_COMPLETE NATURAL win' in log and '[error]' not in log and 'FORCED_POINT' not in log
    assert log.count('READY round=')==1 and 'READY round=1' in log and 'wood=8 wave=1 prep=24' in log
    rows=re.findall(r'NATURAL tag=phase t=([\d.]+) stage=(\w+) wave=(\d+)',log)
    assert [(s,int(w)) for _,s,w in rows]==[('prep',1),('fight',1),('rest',2),('fight',2),('rest',3),
                                            ('fight',3),('rest',4),('fight',4),('win',4)],rows
    assert 23.9<=float(rows[1][0])<=24.4
    assert all(9.7<=float(rows[i+1][0])-float(rows[i][0])<=10.4 for i in (2,4,6)),rows
    for marker in ('tag=equip-farm-G','tag=equip-wood-G','farms=2 double=1','[Grove] DOUBLE +2',
                   '成功拦截 · 链弧已入包','ore result','surge active','RALLY count=4','result=win wave=4',
                   *(f'tag=unlock{i}-gun' for i in range(3,7))):
        assert marker in log,marker
    ore,auto,hand,cost,slots,left=map(int,re.search(
        r'NATURAL_LEDGER opening=8 ore=(\d+) auto=(\d+) hand=(\d+) construction=(\d+) expansion=(\d+) balance=(\d+)',log).groups())
    assert ore>0 and ore%2==0 and auto>0 and slots==68 and 8+ore+auto+hand-cost-slots==left
elif proof['scene']=='stress_scene.lua':
    assert 'ISOLATED_COMPLETE STRESS 9' in log and '[error]' not in log
    assert log.count('STRESS_TIMING cycle=')==log.count('STRESS_CLEAN cycle=')==9
    assert log.count('STRESS_VIEW cycle=')==18 and 'FORCED_POINT' not in log
    assert log.count('WATCH_POINT actor=')==20+25+30*7
    for marker in ('[Construct] ARC hop=2','[Construct] PULSE','HEAL id=','surge active'):
        assert marker in log,marker
else:
    assert 'ISOLATED_COMPLETE F8' in log
if proof['scene']=='contact_scene.lua':
    assert 'FORCED_POINT' not in log and '[error]' not in log
    checks=[r.split('CONTACT_TEST ')[1] for r in log.splitlines() if 'CONTACT_TEST ' in r]
    assert len(checks)==4 and all('ok=true' in r for r in checks),checks
if proof['scene']=='interaction_scene.lua':
    for marker in ('MODEL_UNAVAILABLE','MODEL_RETRY','HUD_ERROR','[error]','WALL_ERROR'):
        assert marker not in log,marker
    for marker in ('CENTER round=','WHEEL distance=3300','UNBLOCKED cancel','RECEIPTS repair=69 refund=1','HOVER rich=48'):
        assert marker in log,marker
if proof['scene']=='world_scene.lua':
    assert '[error]' not in log and 'FORCED_POINT' not in log
    for marker in ('ore active','raid active','surge active','skill=line','skill=fan','skill=circle',
                   'marks=20 trees=14 gate=5','[Loot] 掠夺 · 链弧 +1','RALLY count=4'):
        assert marker in log,marker
if proof['scene']=='loop_scene.lua':
    assert '[error]' not in log and log.count('FACING frame=')==32
    assert 'UNLOCK 3' in log and 'UNLOCK 4' in log and 'STATION 采集+链弧+感能 radius=680' in log
    assert '[Loot] 掠夺 · 疾锋 +1' in log and '[Loot] 掠夺 · 棘甲 +1 · 感能 +1' in log
    # 原 49 名角色与额外的一名游荡精英都要逐一受位置写入监视。
    watched=re.findall(r'WATCH_POINT actor=(\d+)',log)
    assert len(watched)==len(set(watched))==50 and log.count('[WorldEvent] raid active')==1
    assert 'FORCED_POINT' not in log and 'SMASH targets=1' in log
    assert log.count('difference=0.000')==32
    assert log.count('RALLY count=4')==2 and 'FOUR_WAVES_COMPLETE' in log and 'result=win wave=4' in log
    assert 'RANGED source=' in log and '[Meme] 反伤' in log
    for marker in ('[Grove] DOUBLE +2','HEAL id=','ARC hop=2','[Loot] 掠夺 · 生机 +1','[Loot] 掠夺 · 链弧 +1'):
        assert marker in log, marker
    assert '[Grove] HAND +2' in log and '[Grove] AUTO +1' in log
    assert '[Construct] FIRE' in log and '自动采集' in log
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
