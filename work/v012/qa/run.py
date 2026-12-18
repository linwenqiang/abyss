"""Offline only. Read release folder without editing it, save reports only under qa/."""
from pathlib import Path
import argparse, hashlib, json, subprocess, sys, tempfile, zipfile
sys.stdout.reconfigure(encoding="utf-8")
HERE=Path(__file__).resolve().parent
WORK=HERE.parents[1]
OLD=WORK/'demo0322/audit'
sys.path.insert(0,str(OLD))
import check as arch, sdk
sys.path.insert(0,str(HERE.parent/'report'))
sdk.A=HERE
SCRIPT=Path('maps/EntryMap/script')
BASE=WORK/'v011/unzip/Y3-Abyss-Demo0331/Abyss0331'
EXTRACT=HERE.parent/'unzip/Y3-Abyss-Demo0332/Abyss0332'
SRC=HERE.parent/'src'
LIVE=WORK.parent/'outputs/Y3-Abyss-Demo0331/Abyss0331'/SCRIPT
LUA=next((Path.home()/'.vscode/extensions').glob('actboy168.lua-debug-*/runtime/win32-x64/lua54/lua.exe'))
PROBE=WORK/'duel/review/probe.lua'
def sha(b): return hashlib.sha256(b).hexdigest()
def static(project, bundle):
    import read_feedback
    clean=arch.inventory(project)
    if bundle:
        with zipfile.ZipFile(bundle) as z:
            assert z.testzip() is None
            assert len(z.namelist())==len(set(z.namelist()))
            assert all(s.startswith('Y3-Abyss-Demo0332/') and '..' not in Path(s).parts for s in z.namelist())
            launch=z.read('Y3-Abyss-Demo0332/Play.cmd')
            assert launch==(BASE.parent/'Play.cmd').read_bytes().replace(b'Abyss0331',b'Abyss0332')
            assert launch==(project.parent/'Play.cmd').read_bytes()
            assert z.read('Y3-Abyss-Demo0332/先看这里.txt')==(project.parent/'先看这里.txt').read_bytes()
            packed={p.split('/Abyss0332/',1)[1]:z.read(p) for p in z.namelist() if '/Abyss0332/' in p and not p.endswith('/')}
        assert clean==packed, 'release zip and extracted project differ'
        print('zip SHA256',sha(bundle.read_bytes()))
    baseline=arch.inventory(BASE)
    gmp,=[n for n in clean if n.endswith('.gmp')]
    header,sections=arch.parse(clean[gmp])
    oldheader,oldsections=arch.parse(baseline[gmp])
    assert header==oldheader
    m=json.loads(clean['maps/EntryMap/header.map'])
    p=json.loads(clean['header.project'])
    assert p['entry_map']['id']==m['id']==header[0]==int(Path(gmp).stem)
    assert p['entry_map']['name']=='EntryMap' and m['version']==header[1]
    delta=[key for key in sections if sections[key]!=oldsections[key]]
    assert delta==[88],delta
    hashes=arch.script_hashes(sections[88][1])
    arch.match_scripts(hashes,clean)
    arch.check_assets(clean)
    arch.check_ground(sections,{k[len(arch.ENTRY):]:v for k,v in clean.items() if k.startswith(arch.ENTRY)})
    files=sorted(f.name for f in SRC.glob('*.lua'))
    for name in files:
        body=clean[arch.SCRIPT+name]
        assert body==(SRC/name).read_bytes(), 'source differs '+name
        arch.no_qa(name,body)
    changed={k for k in set(clean)|set(baseline) if clean.get(k)!=baseline.get(k)}
    unexpected=changed-{arch.SCRIPT+n for n in files}-{gmp,'header.project'}
    assert not unexpected,unexpected
    print('PASS GMP',sha(clean[gmp]),'74 unchanged sections, section 88 matches',len(hashes),'scripts')
    print('PASS changed from clean 0331',sorted(changed))
    print('PASS release files',len(clean),'tree SHA256',arch.tree_hash(clean))
    for name in files:print(name,hashes[name])
    sdk.APPROVED=tuple(files)
    sdk.sdk(project)
    checklist=clean[arch.SCRIPT+'checklist.lua'].decode('utf8')
    assert len(read_feedback.ITEMS)==6
    for key,name in read_feedback.ITEMS:
        assert ("{'%s','%s'," % (key,name)) in checklist,(key,name)
    print('PASS packaged six F7 questions match feedback reader')
def fixture(mode):
    # Reuse only the SDK and UI event adapter. No checks from its old round rules.
    events=(OLD/'events.lua').read_text(encoding='utf8')
    head=events.split("if arg[10]=='windows' then",1)[0]
    assert head.endswith("emit('ET_GAME_INIT',{})\n")
    head=head.replace('abyss_checklist_0322_','abyss_checklist_0331_' if mode=='baseline' else 'abyss_checklist_0332_')
    head=head.replace("script_path=arg[9]..'/?.lua'", "script_path=arg[9]..'/?.lua;'..arg[9]..'/?/init.lua'")
    head=head.replace("assert(path==arg[9]", "assert(path==arg[9]..'/abyss_tune_0332_1.json' or path==arg[9]..'/abyss_tune_0332_2.json' or path==arg[9]")
    if mode=='baseline': head=head.replace('abyss_tune_0332_','abyss_tune_0331_')
    else:
        head=head.replace("        assert(panel.open and not panel.collapsed and panel.page==tab", """        if tab=='camera' then
            assert(panel.open and panel.page=='tune','F8 did not show trial setup '..nodeText())
            tap(90,146)
        end
        assert(panel.open and not panel.collapsed and panel.page==tab""")
    head=head.replace('local function ground(x,y,ui,role)', 'local function ground(x,y,ui,role) wx,wy=x,y')
    head=head.replace('local function left(x,y,swallowed)', 'local function left(x,y,swallowed) wx,wy=x,y')
    env=(HERE/'env.lua').read_text(encoding='utf8')
    head=head.replace('dofile(main)',env+'\ndofile(main)')
    # Preserve one runner per mode to make stack traces reproducible.
    path=HERE/('adapter-'+mode+'.lua')
    path.write_text(head+'\n'+(HERE/'cases.lua').read_text(encoding='utf8'),encoding='utf8')
    return path
def run(project,mode,quick,case,live_size=False):
    adapter=fixture(mode)
    hud=sdk.manifest(project)
    failures=[]
    global_scenarios=('menu','fallback','cancel','walls','core','pursuit','targets','construction','reset','console','feedback','pressure','adversarial','edge','fieldlog','hover','tuning','free','spill','reschedule','detours','log5','prebuild','waves','continuous','mixed','late','first_session','markers')
    scenarios=[case] if case else (['log5'] if mode=='baseline' else global_scenarios)
    variants=[('local',2560,1369)]
    if not quick and mode!='baseline':
        variants=[(m,w,h) for w,h in ((2560,1369),(1920,1080),(1366,768),(1672,941),(1670,942),(1024,768)) for m in ('local','sync')]
    if live_size:
        variants=[(m,2560,1440) for m in ('local','sync')]
    for platform,w,h in variants:
        logs=[]
        for part in scenarios:
            with tempfile.TemporaryDirectory(dir=HERE) as temp:
                for original in LIVE.glob('abyss_camera_*.json'):
                    (Path(temp)/original.name).write_bytes(original.read_bytes())
                if mode!='baseline':
                    (Path(temp)/'abyss_checklist_0331_1.txt').write_bytes(b'ABYSS0331 1 111111\nOLD\n')
                search=SRC if mode=='source' else project/SCRIPT
                cmd=[LUA,adapter,PROBE,platform,search/'main.lua',str(search/'?.lua'),str(w),str(h),'new',hud,temp,part,mode]
                task=subprocess.run(cmd,cwd=project/SCRIPT,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=30)
                result=task.stdout.decode('utf8','replace').replace('\r\n','\n')
                logs.append(result)
                if part=='first_session' and not task.returncode:
                    import read_feedback
                    rows=[read_feedback.parse(p.read_bytes()) for p in Path(temp).glob('abyss_checklist_0332_*.txt')]
                    assert len(rows)==2 and max(rows)[:2]==(6,'111111')
                    retry=subprocess.run(cmd[:-2]+['first_restart',mode],cwd=project/SCRIPT,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=30)
                    out=retry.stdout.decode('utf8','replace').replace('\r\n','\n')
                    logs.append(out)
                    assert retry.returncode==0 and 'RESULT\t' in out,out[-1300:]
                    print('SESSION REOPEN PASS',platform,w,h,'six test decisions and live adjustments reloaded')
                if part=='tuning' and not task.returncode:
                    records=sorted((json.loads(p.read_bytes())['seq'],p) for p in Path(temp).glob('abyss_tune_0332_*.json'))
                    assert len(records)==2
                    latest=json.loads(records[-1][1].read_bytes())
                    assert latest['build_ms']==5000 and latest['delay']==45
                    retry=subprocess.run(cmd[:-2]+['tune_restart',mode],cwd=project/SCRIPT,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=30)
                    out=retry.stdout.decode('utf8','replace').replace('\r\n','\n')
                    logs.append(out)
                    assert retry.returncode==0 and 'RESULT\t' in out,out[-1300:]
                    print('TUNE PASS',platform,w,'0332 fresh process persisted 45 s / 5 s')
                    backup=json.loads(records[0][1].read_bytes())
                    assert backup['build_ms']==500 and backup['delay']==45
                    records[-1][1].write_bytes(b'{"version":1,"seq":')
                    retry=subprocess.run(cmd[:-2]+['tune_recover',mode],cwd=project/SCRIPT,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=30)
                    out=retry.stdout.decode('utf8','replace').replace('\r\n','\n')
                    logs.append(out)
                    assert retry.returncode==0 and 'RESULT\t' in out,out[-1300:]
                    print('TUNE RECOVER PASS',platform,w,'damaged newest settings recover 45 s / 0.5 s')
                if part=='feedback' and not task.returncode:
                    import read_feedback
                    # Independent process restart, read back player decisions from both tool and Lua.
                    records=sorted((read_feedback.parse(p.read_bytes()),p) for p in Path(temp).glob('abyss_checklist_0332_*.txt'))
                    assert len(records)==2 and records[-1][0][:2]==(8,'210222')
                    for step,marks in (('restart','210222'),('recover','212222')):
                        if step=='recover': records[-1][1].write_bytes(b'ABYSS0332 8 210222\ntruncated\n')
                        retry=subprocess.run(cmd[:-2]+[step,mode],cwd=project/SCRIPT,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=30)
                        out=retry.stdout.decode('utf8','replace').replace('\r\n','\n')
                        logs.append(out)
                        assert retry.returncode==0 and 'REOPEN\t'+marks in out,out[-1300:]
                    print('REOPEN PASS',platform,w,'0332 readback and corrupted latest slot fallback')
                if task.returncode or 'FAIL\t' in result or not 'RESULT\t' in result:
                    failures.append((platform,w,part))
                    print('FAIL',platform,w,part)
                    print('\n'.join(s for s in result.splitlines() if not s.startswith(('PASS','bind','START','LOG','TRACE')))[:2500])
                else: print(result.strip().splitlines()[-1])
                if mode!='baseline':
                    assert (Path(temp)/'abyss_checklist_0331_1.txt').read_bytes()==b'ABYSS0331 1 111111\nOLD\n'
        name=mode+'-live' if live_size else mode
        (HERE/f'{name}-{platform}-{w}{"-"+case if case else ""}.txt').write_text('\n'.join(logs),encoding='utf8')
    print('TOTAL',len(variants)*len(scenarios),'runs, failed',len(failures),failures)
    return bool(failures)
if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--mode',choices=['release','source','baseline','first'],default='release')
    parser.add_argument('--project',type=Path,default=EXTRACT)
    parser.add_argument('--zip',dest='bundle',type=Path)
    parser.add_argument('--quick',action='store_true')
    parser.add_argument('--live-size',action='store_true')
    parser.add_argument('--case')
    parser.add_argument('--static-only',action='store_true')
    args=parser.parse_args()
    project=args.project.resolve() if args.mode=='release' else BASE
    if args.mode=='first': project=HERE/'first/Y3-Abyss-Demo0332/Abyss0332'
    if args.mode=='release': static(project,args.bundle)
    if not args.static_only: sys.exit(run(project,args.mode,args.quick,args.case,args.live_size))
