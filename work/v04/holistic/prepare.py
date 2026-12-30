"""Bake and validate each variant. Serial builds keep the shared tide_art scratch directory exclusive."""
from pathlib import Path
import os,sys,subprocess
os.chdir(Path(__file__).resolve().parents[1])
def command(i,label,*args):
    with open(f'private/{label}{i}.log','wb') as log:
        subprocess.run([sys.executable,'-B',*args],check=True,stdout=log,stderr=subprocess.STDOUT,
                       env={**os.environ,'PYTHONUTF8':'1','ABYSS_TEST_SILENT':'1','ABYSS_BIOME':str(i)})
    print(i,label,flush=True)
def probes(i):
    for j,name in enumerate(['tour','bench','grid']):
        command(i,name,'build.py',f'209{j}{i}','--outputs','../../../outputs','--scene',name+'_scene.lua')

Path('private').mkdir(exist_ok=True)
for i in (1,2,3):
    assert not Path(f'private/ready{i}').exists()
    assert not any(Path(f'private/AbyssV019_209{j}{i}').exists() for j in range(3))
for i in (1,2,3):
    command(i,'bake','biome.py')
    command(i,'offline','-c',"from verify_9804 import offline; import biome;offline('9901',biome.OUT)")
    probes(i)
    Path(f'private/ready{i}').touch(exist_ok=False)
