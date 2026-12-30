"""Offline gates for Native-9804 using the pinned Native-9401 models."""
from verify_9201 import HERE, ROOT, PY, shell
import subprocess, json, concurrent.futures, sys, os
from pathlib import Path
import shutil

report=ROOT/'outputs/V0.18/验真/9804'
asset_root=ROOT if (ROOT/'outputs/V0.3/Y3-Abyss-V03/Native-6612').is_dir() else ROOT.parent
source=asset_root/'outputs'
sdk=source/'V0.3/Y3-Abyss-V03/Native-6612/AbyssV03_6612/maps/EntryMap/script'
legacy=HERE/'private/legacy/管理/工程复验.py'
lua=next((Path.home()/'.vscode/extensions').glob('actboy168.lua-debug-*/runtime/win32-x64/lua54/lua.exe'))
def prepare_legacy():
    # The legacy suite creates temporary directories beside its script. Keep all writes local.
    if legacy.is_file():return
    root=legacy.parents[1]
    files=['outputs/Y3-Abyss-Demo0331.zip','outputs/Y3-Abyss-Demo0332.zip']
    files += [f'outputs/Y3-Abyss-Demo0331/Abyss0331/maps/EntryMap/script/abyss_camera_{i}.json' for i in (1,2)]
    files += ['work/'+item for item in ('handoff.py','handoffs/queue.json','v011/src','v011/report/read_feedback.py',
              'demo0322/audit','duel/review/probe.lua','v012/src','v012/build.py','v012/qa','v012/pack.cjs',
              'v012/questions.py','v012/play.txt')]
    for name in files:
        path=asset_root/name
        dest=root/name
        dest.parent.mkdir(parents=True,exist_ok=True)
        if path.is_dir():
            shutil.copytree(path,dest,dirs_exist_ok=True,ignore=shutil.ignore_patterns('__pycache__','*.log','*.txt','first','.git'))
        else:shutil.copyfile(path,dest)
    legacy.parent.mkdir(parents=True,exist_ok=True)
    shutil.copyfile(ROOT/'管理/工程复验.py',legacy)

def offline(tag='9804',report=report):
    os.environ['ABYSS_TEST_SILENT']='1'
    from soundbank import ensure_bank
    ensure_bank()
    prepare_legacy()
    assert legacy.read_bytes()==(ROOT/'管理/工程复验.py').read_bytes()
    jobs={'L1-insert':[lua,'insert_test.lua'],'L1-legacy':[*PY,legacy],'L1-evidence':[*PY,HERE/'evidence_tests.py'],
          'L1-quit':[shell(),'-NoLogo','-NonInteractive','-NoProfile','-File',HERE/'quit_test.ps1'],
          'L2-depth':[lua,'depth_test.lua'],'L2-fx':[lua,'fx_test.lua']}
    for test in ['slices_test','panel_test','edge_test','preferences','combat_tests','replay']:
        jobs[('L2-' if test in ('combat_tests','replay') else 'L1-')+test]=[*PY,HERE/(test+'.py'),*([source.parent] if test=='edge_test' else [] if test=='preferences' else [sdk])]
    jobs['L0']=[*PY,'build.py',tag,'--outputs',source,'--check']
    os.environ['Y3_VERIFY_ARCHIVE']=str(HERE/'private/verify-fixtures') if (HERE/'private/verify-fixtures/hybrid.json').is_file() else str(asset_root/'v12-y3-verify-system-rd/work/y3-verify/runs')
    for name in ('entity-pipeline','merge-gate','y3-verify'):
        jobs[name]=[*PY,'-m','unittest','discover','-s','work/'+name,'-p','test_*.py','-v']
    jobs['L1-b4']=[*PY,'-m','unittest','discover','-s','work/entity-pipeline/b4','-p','test_*.py','-v']
    jobs['L1-aggro']=[lua,'aggro_test.lua']
    jobs['L1-polish']=[lua,'polish_test.lua']
    jobs['L1-mix']=[shell(),'-NoProfile','-NonInteractive','-File',HERE/'mix_test.ps1']
    jobs['L2-foundation']=[lua,'foundation_test.lua']
    jobs['L2-frontier']=[lua,'frontier_test.lua']
    jobs['L2-ecology']=[lua,'ecology_test.lua']
    from gate_9804 import inputs
    snapshot=inputs()
    folder=report/'offline'
    folder.mkdir(parents=True,exist_ok=True)
    def run(key):
        path=folder/(key+'.log')
        with path.open('wb') as f:
            code=subprocess.run(jobs[key],cwd=HERE if key in ['L0','L1-aggro','L2-frontier','L2-foundation','L2-ecology','L1-polish','L1-insert','L2-depth','L2-fx'] else ROOT,stdout=f,stderr=subprocess.STDOUT).returncode
        body=path.read_text('utf8',errors='replace').strip()
        for name,count in [('entity-pipeline',21),('merge-gate',13),('y3-verify',28)]:
            if key==name: assert f'Ran {count} tests' in body and body.endswith('OK'),body[-600:]
        if key=='L1-legacy':assert 'TOTAL 348 runs, failed 0' in body,body[-600:]
        print(key,code,body[-1050:] if code else body.splitlines()[-1:],flush=True)
        return code
    with concurrent.futures.ThreadPoolExecutor(4) as pool:
        checks=dict(zip(jobs,pool.map(run,jobs)))
    (folder/'checks.json').write_text(json.dumps(checks,indent=2))
    assert not any(checks.values()) and snapshot==inputs()
    (folder/'inputs.json').write_text(json.dumps(snapshot,indent=2))
if __name__=='__main__':
    os.environ.update(PYTHONUTF8='1',PYTHONIOENCODING='utf-8')
    offline()
