"""Exercise an unchanged 9803 source snapshot with the 9804 measurement scene."""
import subprocess,sys,json,hashlib
from pathlib import Path
here=Path(__file__).resolve().parent
old=here.parents[1]/'outputs/V0.18/Y3-Abyss-V018/Native-9803'
source=old/'AbyssV018_9803/maps/EntryMap/script'
manifest=json.loads((old/'build.json').read_bytes())
assert manifest['commit']=='327df43479b6a94e1cc3ebfb7d2469e97e6ad7a8'
assert manifest['source']=={p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in source.glob('*.lua')}
# Restore the pinned mesh and material registry before the packer imports it.
import types
for name in ('field_chunks','field_assets'):
    mod=types.ModuleType(name)
    mod.__file__=str(here/(name+'.py'))
    sys.modules[name]=mod
    code=subprocess.check_output(['git','show',manifest['commit']+':work/v04/'+name+'.py'])
    exec(compile(code,mod.__file__,'exec'),mod.__dict__)
script=subprocess.check_output(['git','show',manifest['commit']+':work/v04/build.py']).decode()
env={'__file__':str(here/'build.py'),'__name__':'baseline_build','reference':source}
exec(compile(script.replace("(W / 'src').glob", "reference.glob"),'9803/build.py','exec'),env)
env['build'](here.parents[2]/'outputs',sys.argv[1],here/'model_scene.lua')
