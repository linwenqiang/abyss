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
    ('F7 blocks start','main.lua',"if k=='SPACE' and selecting() then launch(false)","if k=='SPACE' and selecting() and not camera.expanded() then launch(false)",'menu'),
    ('no wall collisions','wall.lua','y3.ground.set_collision(p,true,true,false)','-- no collision','fallback'),
    ('forgets to refund','wall.lua','wood=wood+d.paid','wood=wood','cancel'),
    ('blocks all following walls','wall.lua','if gap(w,hero)<B.actorGap then',"if M.count()>0 then return w,'needs axis' end\n    if gap(w,hero)<B.actorGap then",'free'),
    ('reverts hero attributes','main.lua','local maxLife,power=320,48','local maxLife,power=160,36','free'),
    ('no attack prompt','main.lua','pointer.hover(player,p)','pointer.hover(player,nil)','hover'),
    ('retains old 30 second timing','main.lua','math.max(0,tune.delay()-info.elapsed)','math.max(0,30-info.elapsed)','tuning'),
    ('no immediate arrival','main.lua',"tune.bind(function() launch(true) end","tune.bind(function() return end",'tuning'),
    ('forgets to apply construction setting','main.lua','wall.setSeconds(seconds)','wall.setSeconds(2)','reschedule'),
    ('redo old greedy script path','checklist.lua',"script_path:match('^(.-)%?')","script_path:match('^(.+)%?')",'feedback'),
    ('forgets to suppress on UI','main.lua','and not camera.typing() and not blocked() then','and not camera.typing() then','hover'),
    ('blocks pre-wave B','main.lua',"if k=='B' then\n        aim,order","if k=='B' and stage~='ready' then\n        aim,order",'prebuild'),
    ('HUD always selects 3','field_hud.lua',"local key='KEY_'..i","local key='KEY_3'",'waves'),
    ('F8 always selects 3','camera_panel.lua',"tune.choose(o.count)","tune.choose(3)",'waves'),
    ('countdown prevents selecting 2','main.lua','if not selecting() or not entries[n] then',"if stage=='prep' or not selecting() or not entries[n] then",'waves'),
    ('B duration buttons disconnected','main.lua',"tune.stepSeconds(k=='TIME_DOWN' and -1 or 1)","local ignored=0",'prebuild'),
    ('wall list disappears during preview','field_hud.lua',"mode=='menu' or mode=='preview' or mode=='work'","mode=='menu' or mode=='work'",'menu'),
    ('second wall requires another B','main.lua',"if kind=='wall' and live(hero) and wall.canBuild('wall') then","if false then",'first_session'),
    ('rotation lost between walls','main.lua',"preview('wall',yaw)","preview('wall',90)",'continuous'),
    ('late hit in 10ms input coalescing window','main.lua','local item=pending.RIGHT','local item=nil','late'),
    ('old swing damages first after switching','main.lua','if u~=beast or (switching and switching~=u) then','if switching and switching~=u then','log5'),
    ('1 to 5 labels ignore actual count','wall.lua','if i<=shownEntries and p~=d.spawn then','if p~=d.spawn then','markers'),
    ('wall direction replaces fourth entry','wall.lua',"mark(3,center,w.yaw==90","mark(43,center,w.yaw==90",'markers'),
    ('missing combat preview hover','main.lua',"and building~='work' and not aim and not camera.typing()","and not building and not aim and not camera.typing()",'hover'),
    ('always charge two wood for segment','buildings.lua',"cost=1,max=5","cost=2,max=5",'first_session'),
]
def main():
    adapter=fixture('mutants')
    hud=sdk.manifest(EXTRACT)
    script=EXTRACT/SCRIPT
    for name,file,old,new,case in mutations:
        body=(script/file).read_text(encoding='utf8')
        assert old in body and old!=new,name
        with tempfile.TemporaryDirectory(dir=HERE) as td:
            d=Path(td)
            for f in (HERE.parents[2]/'outputs/Y3-Abyss-Demo0331/Abyss0331'/SCRIPT).glob('abyss_camera_*.json'):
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
