from pathlib import Path
import subprocess,sys,tempfile
w=Path(__file__).resolve().parent
sys.path.insert(0,str(w/'verify'))
from run import EXTRACT,SCRIPT,LUA,PROBE
s=(w/'verify/adapter-source.lua').read_text(encoding='utf8')
s=s[:s.index('local function route(u,goal,label)')]+(w/'compare.lua').read_text(encoding='utf8')
(w/'compare-run.lua').write_text(s,encoding='utf8')
with tempfile.TemporaryDirectory(dir=w) as tmp:
    d=EXTRACT/SCRIPT if '--release' in sys.argv else w.parent/'v011/unzip/Y3-Abyss-Demo0331/Abyss0331'/SCRIPT
    search=d if '--release' in sys.argv else w/'src'
    cmd=[LUA,w/'compare-run.lua',PROBE,'local',search/'main.lua',str(search/'?.lua'),'1920','1080','new',w/'verify/hud.lua',tmp,'match','release']
    task=subprocess.run(cmd,cwd=d,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=50)
    (w/'compare.log').write_bytes(task.stdout)
    print('\n'.join(line for line in task.stdout.decode('utf8','replace').splitlines() if not line.startswith(('PASS\t','bind'))) [-1500:])
    sys.exit(task.returncode)
