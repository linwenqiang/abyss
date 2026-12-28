"""V0.13 Native-9304 regression entry. Offline by default. Live tests only use the verified private desktop runner."""
import argparse
import concurrent.futures
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

from evidence import SCENES, audit

HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[1]
VISION=ROOT/'work/y3-vision'
REPORT=ROOT/'outputs/V0.13/验真/9304'
PY=[sys.executable,'-B','-X','utf8']


def shell():
    return shutil.which('pwsh') or Path.home()/'.cache/codex-runtimes/codex-primary-runtime/dependencies/native/powershell/pwsh.exe'


def offline(source,legacy,label):
    assert re.fullmatch(r'[\w-]+',label)
    sdk=source/'V0.3/Y3-Abyss-V03/Native-6612/AbyssV03_6612/maps/EntryMap/script'
    assert sdk.is_dir(),sdk
    path=REPORT/'offline'/label
    path.mkdir(parents=True,exist_ok=True)
    gate=Path('管理/工程复验.py')
    assert (legacy/gate).read_bytes()==(ROOT/gate).read_bytes()
    cases={'L0':[*PY,HERE/'build.py','9304','--outputs',source,'--check'],
           'L1-legacy':[*PY,legacy/gate],
           'L1-evidence':[*PY,HERE/'evidence_tests.py'],
           'L1-quit':[shell(),'-NoLogo','-NonInteractive','-NoProfile','-File',HERE/'quit_test.ps1']}
    for test in ('slices_test','panel_test','edge_test','preferences','combat_tests','replay'):
        level='L2-' if test in ('combat_tests','replay') else 'L1-'
        cases[level+test]=[*PY,HERE/(test+'.py'),*([source.parent] if test=='edge_test' else [] if test=='preferences' else [sdk])]
    def run(name):
        log=path/(name+'.log')
        with log.open('wb') as out:
            proc=subprocess.run(cases[name],cwd=ROOT,stdout=out,stderr=subprocess.STDOUT)
        output=log.read_text('utf8',errors='replace')
        tail=output.strip().splitlines()
        print(name,proc.returncode,(tail[-1] if proc.returncode==0 and tail else output[-1800:]),flush=True)
        return proc.returncode
    with concurrent.futures.ThreadPoolExecutor(4) as pool:
        results=dict(zip(cases,pool.map(run,cases)))
    assert not any(results.values()),results
    history=(path/'L1-legacy.log').read_text('utf8')
    assert 'TOTAL 348 runs, failed 0' in history
    output=(path/'L2-combat_tests.log').read_text('utf8')
    for minimum in ('registry extension','map inverse','six slots','transient wheel','720 slot permutations',
                    'nine resets','player IDs 1/2','projection cache','45s uninterrupted gathering','7th through 12th',
                    'peak-gated native melee','concurrent gathering','three-source JG','splash victim order',
                    'simultaneous structure and hero hits','dense map readouts block'):
        assert minimum in output,minimum
    summary={'commit':subprocess.check_output(['git','rev-parse','HEAD'],cwd=ROOT,text=True).strip(),
             'legacy':str(legacy),'source':str(source),'checks':results}
    (path/'index.json').write_text(json.dumps(summary,indent=2,ensure_ascii=False),encoding='utf8')
    print('PASS L0-L2',path)


def live(source,scene,tag):
    assert re.fullmatch(r'93\d{3,6}',tag),tag
    assert os.name=='nt' and not (HERE/'private'/(tag+'.json')).exists()
    subprocess.run(['dotnet','build',VISION/'Probe.csproj','-c','Release','-o',VISION/'bin/app','--nologo'],
                   cwd=ROOT,check=True)
    subprocess.run([*PY,HERE/'build.py',tag,'--outputs',source,'--scene',HERE/(scene+'_scene.lua')],cwd=ROOT,check=True)
    # capture.py makes exactly one fresh copy and checks the job/desktop proof before reading any screenshots.
    run=subprocess.run([*PY,HERE/'capture.py',tag,ROOT],cwd=ROOT,stdout=subprocess.PIPE,text=True,encoding='utf8')
    print(run.stdout,flush=True)
    run.check_returncode()
    folder=Path(run.stdout.splitlines()[0])
    audit(folder,REPORT/'实机')


if __name__=='__main__':
    if not __debug__:
        raise RuntimeError('Assertions must be enabled')
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--outputs',type=Path,default=ROOT.parent/'outputs',help='Directory containing the authorized V0.3 base')
    parser.add_argument('--legacy-root',type=Path,default=HERE/'private/legacy' if (HERE/'private/legacy').is_dir() else ROOT)
    parser.add_argument('--label',default='final')
    parser.add_argument('--live',choices=SCENES)
    parser.add_argument('--tag',help='Unused private build ID, e.g. 930401')
    args=parser.parse_args()
    os.environ['PYTHONUTF8']='1'
    os.environ['PYTHONIOENCODING']='utf-8'
    if args.live:
        if not args.tag:
            parser.error('--live requires a fresh --tag')
        live(args.outputs.resolve(),args.live,args.tag)
    else:
        offline(args.outputs.resolve(),args.legacy_root.resolve(),args.label)
