from pathlib import Path
import shutil,hashlib,json,sys
from isolate import fingerprint
W=Path(__file__).resolve().parent
outputs=W.parents[1]/'outputs'
build=sys.argv[1]
assert build.isdigit()
stage=W/'stage'/('AbyssV02_'+build)
dest=outputs/'V0.2/Y3-Abyss-V02'/('Native-'+build)
proof=json.loads((outputs/'美术/V0.2'/('30-实机对照'+build)/'取证.json').read_bytes())
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
assert proof['build']==build and proof['manifest']['baseline']==digest(next((stage/'maps/EntryMap').glob('*.gmp')))
assert len(proof['frames'])==11
for name,h in proof['manifest']['source'].items():
    assert digest(W/'src'/name)==digest(stage/'maps/EntryMap/script'/name)==h
assert fingerprint(stage)==proof['manifest']['resources']
assert not dest.exists()
assert not any(p.is_symlink() or p.is_junction() for p in stage.rglob('*'))
trial=dest/stage.name
shutil.copytree(stage,trial)
assert fingerprint(trial)==proof['manifest']['resources']
files=[p for p in stage.rglob('*') if p.is_file()]
assert all(digest(p)==digest(trial/p.relative_to(stage)) for p in files)
cmd=(W/'Play.cmd').read_text(encoding='ascii')
assert 'RunAsInvoker' in cmd and ' -Verb ' not in cmd and cmd.count('AbyssV02_TEMPLATE')==1
(dest/'Play.cmd').write_text(cmd.replace('AbyssV02_TEMPLATE',stage.name),encoding='ascii')
print('Verified',len(files),stage.name,proof['manifest']['baseline'])
