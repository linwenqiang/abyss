"""Run a single fresh V0.4 private scene through the existing dual-source guard."""
from pathlib import Path
import sys, json, hashlib, subprocess, shutil, uuid
here=Path(__file__).resolve().parent
tag=sys.argv[1]
assert __debug__ and tag.isascii() and tag.isdigit()
root=Path(sys.argv[2]).resolve()
vision=root/'work/y3-vision'
def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()
proof=json.loads((here/'private'/f'{tag}.json').read_bytes())
src=here/'private'/('AbyssV06_'+tag)
assert proof['scene'] in ('visual.lua','feedback.lua','socket_scene.lua','native_probe.lua','siege_probe.lua')
assert proof['source']=={p.name:digest(p) for p in (here/'src').glob('*.lua')}
assert all(not p.is_junction() and not p.is_symlink() for p in [src,*src.rglob('*')])
folder=here/'private'/('p0_'+uuid.uuid4().hex)
project=folder/'AbyssV02_90'
shutil.copytree(src,project)
assert all(digest(project/path)==sha for path,sha in proof['textures'].items())
mp=project/'maps/EntryMap'
assert proof['scripts']=={p.name:digest(p) for p in (mp/'script').glob('*.lua')}
assert digest(next(mp.glob('*.gmp')))==proof['gmp']
(folder/'proof.json').write_text(json.dumps(proof,indent=2))
print(folder,flush=True)
subprocess.run(['dotnet',vision/'bin/app/Probe.dll',folder,proof['gmp'].upper()],check=True)
s=(folder/'90.session').read_text()
assert 'workWindows=0 empty=True closed=True' in s and 'input=internal-scene-only' in s
log=(mp/'script/.log/lua_player01_test_account1.log').read_text(encoding='utf8')
assert 'ISOLATED_COMPLETE F8' in log and 'FRAME_ERROR' not in log
if proof['scene']=='native_probe.lua':
    assert 'NATIVE_DONE' in log
    sys.exit(0)
if proof['scene']=='visual.lua':
    token='a'*32
    assert (mp/'script'/f'abyss_quit_{token}.txt').read_text()==token
screens=Path('E:/y3/games/2.0/game/LocalData/mcp_screenshots')
for i in range(1,10):
    assert f'P0SIZE {i} 2560 1440' in log
    shutil.copyfile(screens/f"{proof['prefix']}{i:04d}.png",folder/f'e{i}.png')
    sample=next(x.split(',')[0] for x in (folder/'window.csv').read_text().splitlines() if x.split(',')[1]==str(i))
    shutil.copyfile(folder/f'p{int(sample):03d}.png',folder/f'w{i}.png')
