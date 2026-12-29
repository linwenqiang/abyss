"""Exercise an unchanged 9802 source snapshot with the 9803 measurement scene."""
import subprocess,sys,json,hashlib
from pathlib import Path
here=Path(__file__).resolve().parent
old=here.parents[1]/'outputs/V0.18/Y3-Abyss-V018/Native-9802'
source=old/'AbyssV018_9802/maps/EntryMap/script'
manifest=json.loads((old/'build.json').read_bytes())
assert manifest['commit']=='529cadcd957e705d878749d5492c7516f25aadbe'
assert manifest['source']=={p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in source.glob('*.lua')}
script=subprocess.check_output(['git','show',manifest['commit']+':work/v04/build.py']).decode()
env={'__file__':str(here/'build.py'),'__name__':'baseline_build','reference':source}
exec(compile(script.replace("(W / 'src').glob", "reference.glob"),'9802/build.py','exec'),env)
env['build'](here.parents[2]/'outputs',sys.argv[1],here/'grid_scene.lua')
