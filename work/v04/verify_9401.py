"""Offline gates for 9401. Stage before the editor import, then verify the final package."""
from verify_9201 import HERE, ROOT, PY, shell
import subprocess, json, concurrent.futures, sys, os
from pathlib import Path

report=ROOT/'outputs/V0.14/验真'
source=ROOT.parent/'outputs'
sdk=source/'V0.3/Y3-Abyss-V03/Native-6612/AbyssV03_6612/maps/EntryMap/script'
legacy=HERE/'private/legacy/管理/工程复验.py'
lua=next((Path.home()/'.vscode/extensions').glob('actboy168.lua-debug-*/runtime/win32-x64/lua54/lua.exe'))
def offline(stage):
    assert legacy.read_bytes()==(ROOT/'管理/工程复验.py').read_bytes()
    jobs={'L1-legacy':[*PY,legacy],'L1-evidence':[*PY,HERE/'evidence_tests.py'],
          'L1-quit':[shell(),'-NoLogo','-NonInteractive','-NoProfile','-File',HERE/'quit_test.ps1'],
          'L2-depth':[lua,'depth_test.lua']}
    for test in ['slices_test','panel_test','edge_test','preferences','combat_tests','replay']:
        jobs[('L2-' if test in ('combat_tests','replay') else 'L1-')+test]=[*PY,HERE/(test+'.py'),*([source.parent] if test=='edge_test' else [] if test=='preferences' else [sdk])]
    if stage:
        jobs['L0-stage']=[*PY,'import_9401.py']
    else: jobs['L0']=[*PY,'build.py','9401','--outputs',source,'--check']
    folder=report/('stage' if stage else 'offline')
    folder.mkdir(parents=True,exist_ok=True)
    def run(key):
        path=folder/(key+'.log')
        with path.open('wb') as f:
            code=subprocess.run(jobs[key],cwd=HERE if key in ['L0','L0-stage','L2-depth'] else ROOT,stdout=f,stderr=subprocess.STDOUT).returncode
        body=path.read_text('utf8',errors='replace').strip()
        if key=='L1-legacy':assert 'TOTAL 348 runs, failed 0' in body,body[-600:]
        print(key,code,body[-1050:] if code else body.splitlines()[-1:],flush=True)
        return code
    with concurrent.futures.ThreadPoolExecutor(4) as pool:
        checks=dict(zip(jobs,pool.map(run,jobs)))
    (folder/'checks.json').write_text(json.dumps(checks,indent=2))
    assert not any(checks.values())
if __name__=='__main__':
    os.environ.update(PYTHONUTF8='1',PYTHONIOENCODING='utf-8')
    offline('--stage' in sys.argv)
