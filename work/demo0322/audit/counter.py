from run import A,SCRIPT,DEMO,lua,probe,manifest
from pathlib import Path
import tempfile,sys,subprocess
probeCases="""
do
    page('camera')
    tap(515,86);key('KEY_2')
    local active=units[#units]
    key('R')
    assert(panel.typing() and active.exist)
    button(5)
    print('HUD restart while editing',panel.typing(),active.exist,distance)
    assert(not active.exist and not panel.typing() and distance==2700, 'mouse restart ignored')
end
return
"""
def run(project):
    hud=manifest(project)
    script=(A/'events.lua').read_text('utf8')
    with tempfile.TemporaryDirectory(dir=A) as td:
        event=Path(td)/'probe.lua'
        event.write_text(script[:script.index("check('reset centers")]+probeCases,'utf8')
        for mode in ('local','sync'):
            job=subprocess.run([lua,event,probe,mode,'main.lua','./?.lua','1920','1080','new',hud,td],cwd=project/SCRIPT,timeout=10,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
            result=job.stdout.decode('utf8','replace').splitlines()
            print(mode,job.returncode,*result[result.index(next(n for n in result if n.startswith('HUD restart'))):],sep='\n')
if __name__=='__main__':
    run(Path(sys.argv[1]).resolve() if len(sys.argv)>1 else DEMO/'Abyss0322')
