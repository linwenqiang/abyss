"""Timed V02 gameplay and camera observations on an authorized copy."""
import argparse,csv,subprocess,shutil
from pathlib import Path
from types import SimpleNamespace
from observe import prepare,here,need,inject,compile_probe,project,screens
from verify import read
from v02 import install
from route_check import export

def compile_steps(rows):
    last=n=0
    lines=[]
    for t,op,*args in rows:
        t=float(t)
        need(last<t<=90,'times must increase within 90s')
        last=t
        if op=='focus':
            role,d=args
            need(role in ('hero','mast','bow','enemy') and d in ('1800','4200'),'focus')
            cmd=f"focus('{role}',{d})"
        elif op in ('move','select','build'):
            a=list(map(int,args))
            key=a.pop(0) if op=='build' else None
            x,y=a
            need(key is None or key in (1,3),'unsupported build')
            cmd=f"command('KEY_{key}'); command('Q'); " if key else ''
            button='RIGHT' if op=='move' else 'LEFT'
            cmd+=f"hit('{button}',{x},{y})"
        else:
            need(not args,'unexpected arguments')
            if op=='shot':n+=1
            cmd={'shot':f'shot({n})','pan':"camera.setOption('speed',2);require('camera_panel').sample={.999,.5}",
                 'stop':"require('camera_panel').sample=nil",'center':'camera.center()'}[op]
        lines.append(f'at({t},function() {cmd} end)')
    need(n>0,'missing shots')
    lines.append(f"at({last+3},function() trace('ISOLATED_COMPLETE') end)")
    return '\n'.join(lines)

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('plan',type=Path)
    p.add_argument('--source',required=True)
    p.add_argument('--sha256',required=True)
    p.add_argument('--actors',nargs='+',choices=['hero','mast','bow','enemy'],default=['hero'])
    p.add_argument('--run',action='store_true')
    a=p.parse_args()
    src=(project/a.source).resolve()
    need(src.is_relative_to(project/'outputs') and len(list((src/'maps/EntryMap').glob('*.gmp')))==1,'expected one approved output map')
    scene=SimpleNamespace(SOURCE=src,SHA256=a.sha256.upper(),__name__='v02')
    rows=list(csv.reader(a.plan.read_text('utf-8-sig').splitlines()))
    steps=compile_steps(rows)
    def instrument(sc,tag):
        cam=sc/'camera02.lua'
        mark='local function mouse()'
        cam.write_bytes(inject(cam.read_text('utf8'),mark,mark+"\n    local v=require('camera_panel').sample or {.5,.5}\n    if v then return v[1],v[2] end").encode())
        tower=sc/'tower.lua'
        tower.write_bytes(inject(tower.read_text('utf8'),'    w.ready=0','    w.ready=0\n    T.diagTower=w').encode())
        lua=(here/'replay.lua').read_text('utf8').replace('RUN_ID',tag).replace('STEPS',steps)
        install(sc,lua,inject)
        return dict(schema='route-1',origin=src.relative_to(project).as_posix(),steps=rows)
    folder,m=prepare(scene,instrument=instrument)
    if not a.run:return
    subprocess.run(['dotnet',str(compile_probe()),str(folder),m['build']],check=True)
    session=(folder/'90.session').read_text()
    print(session)
    need('workWindows=0 empty=True closed=True' in session,'isolation')
    log=(folder/'AbyssV02_90/maps/EntryMap/script/.log/lua_player01_test_account1.log').read_text('utf8',errors='replace')
    lines=[r for r in log.splitlines() if '[error]' in r.lower() or any(s in r for s in ('ACTOR ','P0SHOT ','ISOLATED_COMPLETE','[Tower] hit','FRAME_ERROR'))]
    (folder/'engine.txt').write_text('\n'.join(lines),'utf8')
    for i in range(1,1+sum(r[1]=='shot' for r in rows)):
        srcpng=screens/f'{folder.name}_{i:04}.png'
        read(srcpng)
        shutil.copyfile(srcpng,folder/f'e{i}.png')
    print(*[r for r in lines if 'P0SHOT ' in r],sep='\n')
    export(folder,a.actors)
if __name__=='__main__':main()
