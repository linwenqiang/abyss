"""Check that known-bad game behavior trips the independent offline tests.
Only edits transient copies of the candidate under qa/. No edits to its distribution or src/.
"""
from run import EXTRACT,SCRIPT,HERE,LUA,PROBE,fixture,sdk,sha
from pathlib import Path
import tempfile,subprocess
mutations=[
    ('invisible preview freezes valid placement','wall.lua',"if not reason and not d.model and not d.spec.unit then","if not reason and not d.model then",'fallback'),
    ('all deaths end match','main.lua','if live(hero) and aliveCount()>0 then','if live(hero) and aliveCount()==total then','targets'),
    ('cannot switch lock','main.lua','focus=u\n    beast,order,aim,dest=u,',"if order=='attack' then return end\n    focus=u\n    beast,order,aim,dest=u,",'targets'),
    ('east entry follows hero','main.lua','local p=entries[i]',"local p=y3.point.create(hero:get_point():get_x()+1200,105)",'pursuit'),
    ('only first pursues','main.lua','if live(u) then wall.hunt(u,hero)','if u==enemies[1] and live(u) then wall.hunt(u,hero)','pursuit'),
    ('combat blocks construction','main.lua',"if k=='B' then\n        aim,order","if k=='B' and stage~='fight' then\n        aim,order",'construction'),
    ('wall allows melee','wall.lua','return not wall or not crosses(wall,a,b,0)','return true','walls'),
    ('F8 does not guard start','main.lua',"k=='SPACE' and not camera.expanded()","k=='SPACE'",'menu'),
    ('no wall collisions','wall.lua','y3.ground.set_collision(p,true,true,false)','-- no collision','fallback'),
]
def main():
    adapter=fixture('mutants')
    hud=sdk.manifest(EXTRACT)
    script=EXTRACT/SCRIPT
    for name,file,old,new,case in mutations:
        body=(script/file).read_text(encoding='utf8')
        assert old in body,name
        with tempfile.TemporaryDirectory(dir=HERE) as td:
            d=Path(td)
            for src in script.glob('*.lua'):
                (d/src.name).write_bytes(src.read_bytes())
            (d/file).write_text(body.replace(old,new),encoding='utf8')
            cmd=[LUA,adapter,PROBE,'local',d/'main.lua',str(d/'?.lua'),'2560','1369','new',hud,d,case,'mutants']
            job=subprocess.run(cmd,cwd=script,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=20)
            out=job.stdout.decode('utf8','replace')
            failed=[s for s in out.splitlines() if s.startswith('FAIL\t') or 'lua.exe:' in s]
            assert 'START\t' in out and 'stack overflow' not in out and job.returncode and failed,(name,out[-1000:])
            print('DETECTED',name,failed[0][:220])
    print('PASS',len(mutations),'faults detected')
if __name__=='__main__': main()
