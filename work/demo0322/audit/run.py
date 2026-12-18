"""Run Lua 5.4 integration and replay checks without starting Y3."""
from pathlib import Path
import argparse, json, sys
sys.stdout.reconfigure(encoding="utf8")
import subprocess
from check import audit, DEMO, SCRIPT
from sdk import sdk,manifest
import tempfile
A=DEMO/'audit'
lua=next((Path.home()/'.vscode/extensions').glob('actboy168.lua-debug-*/runtime/win32-x64/lua54/lua.exe'))
probe=DEMO.parent/'duel/review/probe.lua'

def adopted(cmd,hud,project):
    base=DEMO.parents[1]/'outputs/Y3-Abyss-Demo0321/Abyss0321'/SCRIPT
    files={p.name:p.read_bytes() for p in base.glob('abyss_camera_*.json')}
    assert sorted(json.loads(data)['seq'] for data in files.values())==[9,10]
    actual=json.loads(files['abyss_camera_2.json'])
    assert actual==dict(version=2,seq=10,width=2560,height=1369,actual_distance=4200,
                        settings=dict(distance=4200,edge=1,speed=3,center_ms=0,follow=1))
    with tempfile.TemporaryDirectory(dir=A) as temp:
        for name,data in files.items():
            (Path(temp)/name).write_bytes(data)
        (Path(temp)/'abyss_checklist_0321_1.txt').write_bytes(b'111111')
        job=subprocess.run(cmd+[hud,temp,'current'],cwd=project/SCRIPT,timeout=30,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
        report=job.stdout.decode('utf8','replace').replace('\r\n','\n')
        (A/f'{project.name}-current-{cmd[3]}-{cmd[6]}.txt').write_text(report,encoding='utf8')
        print(report.strip().splitlines()[-1] if not job.returncode else report)
        job.check_returncode()
        assert all((Path(temp)/k).read_bytes()==v and (base/k).read_bytes()==v for k,v in files.items())
        assert (Path(temp)/'abyss_checklist_0321_1.txt').read_bytes()==b'111111'

def legacy(cmd,hud,project):
    base=DEMO.parents[1]/'outputs/Y3-Abyss-Demo03/Abyss03'/SCRIPT
    prior=[base/f'abyss_camera_{i}.json' for i in (1,2)]
    contents=[p.read_bytes() for p in prior]
    chosen=max((json.loads(c) for c in contents),key=lambda r:r['seq'])
    assert chosen['seq']==3 and chosen['A']==dict(distance=4200,edge=1,speed=0,center_ms=0,follow=1)
    with tempfile.TemporaryDirectory(dir=A) as temp:
        for p,data in zip(prior,contents):
            (Path(temp)/p.name).write_bytes(data)
        for i in (1,2): (Path(temp)/f'abyss_checklist_0322_{i}.txt').write_text('100x01')
        check=subprocess.run(cmd+[hud,temp,'legacy'],cwd=project/SCRIPT,timeout=30,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
        report=check.stdout.decode('utf8','replace').replace('\r\n','\n')
        (A/f'{project.name}-legacy-{cmd[3]}.txt').write_text(report,encoding='utf8')
        print(report.strip().splitlines()[-1] if not check.returncode else report)
        check.check_returncode()
        record=json.loads((Path(temp)/prior[1].name).read_bytes())
        assert record['version']==2 and record['seq']==4 and record['settings']==(chosen['A']|{'edge':0})
        assert 'A' not in record and 'B' not in record and 'selected' not in record
        assert record['width']==2560 and record['height']==1369
        assert (Path(temp)/prior[0].name).read_bytes()==contents[0]
        print("PASS migration v1 sequence 3 to v2 sequence 4",record)
    assert all(p.read_bytes()==data for p,data in zip(prior,contents))

def run(project):
    audit(project)
    sdk(project)
    hud=manifest(project)
    for w,h in ((1920,1080),(1366,768),(2560,1369),(1670,942),(1672,941),(1024,768)):
        for mode in ('local','sync'):
            cmd=[lua,A/'events.lua',probe,mode,'main.lua','./?.lua',str(w),str(h),'new']
            if w==2560:
                legacy(cmd,hud,project)
            adopted(cmd,hud,project)
            with tempfile.TemporaryDirectory(dir=A) as temp:
                run=subprocess.run(cmd+[hud,temp],cwd=project/SCRIPT,timeout=30,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
                if run.returncode==0:
                    restarted=subprocess.run(cmd+[hud,temp,'restart'],cwd=project/SCRIPT,timeout=30,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
                    recovered=restarted.stdout.decode('utf8','replace').replace('\r\n','\n')
                    (A/f'{project.name}-restart-{mode}-{w}.txt').write_text(recovered,encoding='utf8')
                    print(recovered.strip().splitlines()[-1] if not restarted.returncode else recovered)
                    restarted.check_returncode()
            report=run.stdout.decode('utf8','replace').replace('\r\n','\n')
            (A/f'{project.name}-events-{mode}-{w}.txt').write_text(report,encoding='utf8')
            print(report.strip().splitlines()[-1] if not run.returncode else report)
            run.check_returncode()

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('project',type=Path,nargs='?',default=DEMO/'Abyss0322')
    args=parser.parse_args()
    run(args.project.resolve())
