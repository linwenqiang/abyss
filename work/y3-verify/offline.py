"""Offline prerequisites. Reuse V0.11 tests; legacy 348 is optional and separate."""
from pathlib import Path
import argparse
import shutil
import subprocess
import sys
import tempfile
import time
from run import HERE, ROOT, RUNS, MAP, BASE, locate, local_env, save

GAME = HERE.parent / 'v04'


def legacy(scratch, base):
    # The worktree intentionally lacks ignored ZIPs and private camera profiles.
    # Reassemble inputs only under the disposable F: test root.
    required = ['管理/工程复验.py', 'work/handoff.py', 'work/handoffs/queue.json',
                'work/v011/src', 'work/v011/report/read_feedback.py', 'work/demo0322/audit',
                'work/demo0322/audit/events.lua', 'work/demo0322/audit/hud.lua',
                'work/duel/review/probe.lua', 'work/v012/src', 'work/v012/build.py', 'work/v012/qa',
                'work/v012/pack.cjs', 'work/v012/questions.py', 'work/v012/play.txt',
                'outputs/Y3-Abyss-Demo0331.zip', 'outputs/Y3-Abyss-Demo0332.zip']
    for number in (1, 2):
        required.append(f'outputs/Y3-Abyss-Demo0331/Abyss0331/maps/EntryMap/script/abyss_camera_{number}.json')
    for path in required:
        src, target = ROOT / path, scratch / path
        if not src.exists():
            src = base / path
        target.parent.mkdir(parents=True, exist_ok=True)
        if src.is_dir():
            shutil.copytree(src, target, ignore=shutil.ignore_patterns('*.log','__pycache__'))
        else:
            shutil.copyfile(src, target)
    # Native-0332 compares archive entries byte for byte. Git checkout converts
    # several specific historical Lua files to CRLF. Use the pinned blobs here.
    for version in ('v011','v012'):
        for lua in (scratch / 'work' / version / 'src').glob('*.lua'):
            name=lua.relative_to(scratch).as_posix()
            blob=subprocess.check_output(['git','show',BASE+':'+name],cwd=ROOT)
            if blob.replace(b'\r\n',b'\n') != lua.read_bytes().replace(b'\r\n',b'\n'):
                raise ValueError(f'Non-EOL local difference in {name}')
            lua.write_bytes(blob)
    return [scratch / '管理/工程复验.py']


def execute(args):
    local_env()
    proof_dir = locate(args.outputs)
    results = {}
    def record(name, command):
        start = time.perf_counter()
        proc = subprocess.run([sys.executable, '-B', '-X', 'utf8', *command], cwd=ROOT,
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        (RUNS / f'{name}.log').write_bytes(proc.stdout)
        text = proc.stdout.decode('utf8',errors='replace')
        passed = [s[:240] for s in text.splitlines() if s.startswith(('PASS','OK','SIEGE','QUEUE','Rebuild OK','Restor','Verified','总计','汇总'))]
        total = [s for s in text.splitlines() if s.startswith('TOTAL ')]
        results[name] = {'returncode':proc.returncode,'seconds':round(time.perf_counter()-start,3),
                         'lines':len(text.splitlines()),'summary':passed[-16:]+total}
        if name=='legacy348' and total!=['TOTAL 348 runs, failed 0 []']:
            results[name].update(returncode=2,error='missing confirmation of 348 successful runs')
        print(name, proc.returncode, results[name]['seconds'], text.strip()[-400:], flush=True)

    with tempfile.TemporaryDirectory(dir=RUNS) as tmp:
        sdk = Path(tmp) / 'script'
        shutil.copytree(proof_dir / 'AbyssV011_9101' / MAP / 'script' / 'y3', sdk / 'y3')
        for name in ('replay','combat_tests','panel_test','slices_test'):
            record(name, [GAME / (name + '.py'), sdk])
        save(RUNS/'offline.json',results)
        if args.legacy:
            try:
                record('legacy348', legacy(Path(tmp) / 'legacy', proof_dir.parents[3]))
            except (OSError,ValueError,subprocess.CalledProcessError) as exc:
                results['legacy348']=dict(returncode=2,error=str(exc))
                print('Legacy suite not run:',exc,file=sys.stderr)
    save(RUNS/'offline.json',results)
    return int(any(r['returncode'] for r in results.values()))


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--outputs',type=Path)
    parser.add_argument('--legacy',action='store_true',help='requires old 0331/0332 archives and camera samples')
    sys.exit(execute(parser.parse_args()))
