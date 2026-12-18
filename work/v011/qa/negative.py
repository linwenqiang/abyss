"""Check that known-bad game behavior trips the independent offline tests.
Only edits transient copies of the candidate under qa/. No edits to its distribution or src/.
"""
from run import EXTRACT,SCRIPT,HERE,LUA,PROBE,fixture,sdk,sha
from pathlib import Path
import tempfile,subprocess
mutations=[
    ('invisible preview freezes valid placement','wall.lua',"local allowed,why=M.canBuild(d.kind)","if not d.model then return false,'model unavailable' end\n    local allowed,why=M.canBuild(d.kind)",'fieldlog'),
    ('all deaths end match','main.lua','if live(hero) and aliveCount()>0 then','if live(hero) and aliveCount()==total then','targets'),
    ('cannot switch lock','main.lua','focus=u\n    beast,order,aim,dest=u,',"if order=='attack' then return end\n    focus=u\n    beast,order,aim,dest=u,",'targets'),
    ('east entry follows hero','main.lua','local p=entries[i]',"local p=y3.point.create(hero:get_point():get_x()+1200,105)",'pursuit'),
    ('only first pursues','main.lua','if live(u) then wall.hunt(u,hero)','if u==enemies[1] and live(u) then wall.hunt(u,hero)','pursuit'),
    ('combat blocks construction','main.lua',"if k=='B' then\n        aim,order","if k=='B' and stage~='fight' then\n        aim,order",'construction'),
    ('wall allows melee','wall.lua','return clear(wall,a,b,0)','return true','walls'),
    ('F7 blocks start','main.lua',"elseif k=='SPACE' then\n            beginAt","elseif k=='SPACE' and not camera.expanded() then\n            beginAt",'menu'),
    ('no wall collisions','wall.lua','y3.ground.set_collision(p,true,true,false)','-- no collision','fallback'),
    ('forgets to refund','wall.lua','wood=wood+d.paid','wood=wood','cancel'),
    ('blocks all following walls','wall.lua','if gap(w,hero)<B.actorGap then',"if M.count()>0 then return w,'needs axis' end\n    if gap(w,hero)<B.actorGap then",'free'),
    ('reverts hero attributes','main.lua','local maxLife,power=320,48','local maxLife,power=160,36','free'),
    ('no attack prompt','main.lua','pointer.hover(player,p)','pointer.hover(player,nil)','hover'),
    ('retains old 30 second timing','main.lua','math.max(0,tune.delay()-info.elapsed)','math.max(0,30-info.elapsed)','tuning'),
    ('no immediate arrival','main.lua',"if stage=='prep' then skipDelay=true end","if stage=='prep' then skipDelay=false end",'tuning'),
    ('forgets to apply construction setting','main.lua','wall.setSeconds(seconds)','wall.setSeconds(2)','reschedule'),
    ('redo old greedy script path','checklist.lua',"script_path:match('^(.-)%?')","script_path:match('^(.+)%?')",'feedback'),
    ('forgets to suppress on UI','main.lua','and not camera.typing() and not blocked() then','and not camera.typing() then','hover'),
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
            for f in (HERE.parents[2]/'outputs/Y3-Abyss-Demo0330/Abyss0330'/SCRIPT).glob('abyss_camera_*.json'):
                (d/f.name).write_bytes(f.read_bytes())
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
