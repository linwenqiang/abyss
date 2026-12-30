"""Serialize private-desktop captures and stop immediately on any failure."""
import sys,os,subprocess,time
from pathlib import Path
here=Path(__file__).resolve().parents[1]
os.chdir(here)
def execute(i,*steps):
    print(time.ctime(),i,steps,flush=True)
    subprocess.run([sys.executable,'-B','holistic/run.py',*steps],env={**os.environ,'ABYSS_BIOME':str(i)},check=True)
for name in sys.argv[1:]:
    for i in [1,2,3]:
        if name=='package':
            execute(i,'package')
            continue
        index=dict(tour=0,bench1=1,bench2=1,grid=2)[name]
        tag=f'209{index}{i}'
        limit=time.monotonic()+260
        while not (Path(f'private/{tag}.json').exists() and Path(f'private/ready{i}').exists()):
            assert time.monotonic()<limit
            time.sleep(2)
        execute(i,f'play:{name}:{tag}')
