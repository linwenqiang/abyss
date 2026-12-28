"""Build a Native-9101 verification copy. Only --run can launch Y3."""
import argparse
import datetime as dt
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time
import uuid

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
RUNS = HERE / 'runs'
VISION = HERE.parent / 'y3-vision'
MAP = Path('maps/EntryMap')
COPY = 'AbyssV02_90'  # fixed sandbox directory name of Private30, not the game version
LOG = MAP / 'script/.log/lua_player01_test_account1.log'
SCREENS = Path('E:/y3/games/2.0/game/LocalData/mcp_screenshots')
SOURCE = Path('V0.11/Y3-Abyss-V011/Native-9101')
BASE = 'd6b8f5824a049fae8c959a8fd6a775cd9e659d8b'
GMP = 'ef782170ecb4d0edd113ddafab668db63399eedb8cb8a1417a1a58941f7ae704'
PROOF = '4e5c2017b04e5e4877d04673e34ec706b7732589f972a2659567a395bd74c4c2'
GUARD = 'b6f820c1e329d4b9ffaf27e9c5faf21b51490227bc524a575cc5ebb6253eb079'
sys.path.insert(0, str(HERE.parent / 'demo0322/audit'))
try:
    import check
finally:
    # The historical audit also ships a run.py. Never let it shadow this tool.
    sys.path.pop(0)
import install


def need(ok, why):
    if not ok:
        raise ValueError(why)


def sha(p):
    with p.open('rb') as f:
        return hashlib.file_digest(f, 'sha256').hexdigest()


def save(file, value):
    file.write_text(json.dumps(value, ensure_ascii=False, indent=2) + '\n', 'utf8')


def artifacts(out):
    """Hash the actual inputs to adjudication. A checksum is not an external signature."""
    proof = [out / n for n in ('manifest.json','90.session','input.csv','windows.csv','engine.log')]
    proof.extend(sorted(out.glob('*.png')))
    need(all(p.is_file() and not p.is_symlink() for p in proof), 'missing evidence or symlink')
    return {p.name:sha(p) for p in proof}


def seal(out):
    target = out / 'checksums.json'
    need(not target.exists(), 'do not overwrite capture checksums')
    save(target,artifacts(out))


def replace(sc, name, before, after):
    path = sc / name
    data = path.read_text('utf8')
    need(data.count(before) == 1, 'unexpected or ambiguous anchor: ' + before)
    path.write_bytes(data.replace(before, after).encode())


def check_quota():
    # Inspect only this thread's own rate-limit events, never copy session content.
    thread = os.environ.get('CODEX_THREAD_ID', '')
    if not re.fullmatch(r'[0-9a-f-]{36}', thread):
        return None
    home = Path(os.environ.get('CODEX_HOME', Path.home() / '.codex'))
    for age in range(2):
        day = dt.date.today() - dt.timedelta(days=age)
        d = home / 'sessions' / day.strftime('%Y/%m/%d')
        for file in d.glob(f'*-{thread}.jsonl'):
            with file.open('rb') as f:
                f.seek(max(0, file.stat().st_size - 8_000_000))
                for line in reversed(f.readlines()):
                    if b'"type":"token_count"' not in line or not line.startswith(b'{'):
                        continue
                    try:
                        info = json.loads(line)['payload'].get('rate_limits')
                    except (ValueError, KeyError):
                        continue
                    if info and info.get('limit_id') == 'codex':
                        return 100 - max((info.get(k) or {}).get('used_percent', 0)
                                         for k in ['primary', 'secondary'])
    return None


def preflight():
    remaining = check_quota()
    need(remaining is None or remaining > 10, 'quota reserve reached, no new experiment')
    result = subprocess.run(['tasklist.exe', '/FI', 'IMAGENAME eq Game_x64h.exe', '/FO', 'CSV', '/NH'],
                            check=True, stdout=subprocess.PIPE, creationflags=subprocess.CREATE_NO_WINDOW)
    need(b'game_x64h.exe' not in result.stdout.lower(), 'Y3 busy, no launch or termination. Retry after it exits.')
    return remaining


def local_env():
    tmp = RUNS / 'tmp'
    tmp.mkdir(exist_ok=True, parents=True)
    os.environ.update(TMP=str(tmp), TEMP=str(tmp), TMPDIR=str(tmp), DOTNET_CLI_TELEMETRY_OPTOUT='1')


def locate(outputs=None):
    candidates = [outputs] if outputs else [ROOT / 'outputs', ROOT.parent / 'outputs']
    base = next((out / SOURCE for out in candidates if (out / SOURCE / 'build.json').is_file()), None)
    need(base, 'pass --outputs for approved Native-9101')
    return base.resolve()


def prepare(scene, outputs=None, fault='none', capture='paired'):
    need(__debug__, 'assertions required')
    local_env()
    depth = scene in ('natural9401','depth9401')
    if depth:
        version=json.loads((HERE/'9401.json').read_bytes())
        base=(outputs or ROOT/'outputs')/'V0.14/Y3-Abyss-V014/Native-9401'
    else:
        base = locate(outputs)
        version=dict(proof=PROOF,gmp=GMP,release='9101',project='AbyssV011_9101',commit=BASE)
    proof = base / 'build.json'
    need(sha(proof) == version['proof'], 'Native manifest changed')
    meta = json.loads(proof.read_bytes())
    src = base / version['project']
    need(not any(p.is_symlink() or p.is_junction() for p in [src, *src.rglob('*')]), 'links in source')
    g, = (src / MAP).glob('*.gmp')
    need(version['gmp'] == meta['gmp'] == sha(g), 'map digest')
    need(meta['source'] == {p.name: sha(p) for p in (HERE.parent / 'v04/src').glob('*.lua')}, 'worktree source differs')
    need(meta['source'] == {p.name: sha(p) for p in (src / MAP / 'script').glob('*.lua')}, 'loose source differs')
    need(meta['release'] == version['release'] and ('Native-'+version['release']) in (src/MAP/'script/release_notes.lua').read_text('utf8'), 'release')
    guard = 'c6e11869d4141d0656cc8edaa03834ce07c93b7659e7abdc7da8faf081642523' if depth else GUARD
    need(check.sha((VISION / 'Private30.cs').read_text('utf8').encode()) == guard, 'review changed guard first')
    tag = 'p0_' + uuid.uuid4().hex[:16]
    out = RUNS / tag
    project = out / COPY
    out.mkdir()
    print(out, flush=True)
    shutil.copytree(src, project, ignore=shutil.ignore_patterns('.log', '*.log', 'abyss_*.*'))
    sc = project / MAP / 'script'
    (sc / '.log').mkdir()
    need(all(sha(project / p) == digest for p, digest in (meta['textures'] | meta['monsters']).items()), 'assets')
    replace(sc, 'main.lua', '    fitWindow(false)', '    -- Window size owned by Private30 in this copy.')
    if scene == 'suite':
        install.instrument(sc, replace, fault)
    else:
        need(fault == 'none' and capture == 'paired', 'only suite supports faults and capture modes')
    if depth:
        replace(sc,'camera02.lua','local function mouse()', 'local function mouse()\n    do return .5,.5 end')
        replace(sc,'field_hud.lua','local function cursor()', "local function cursor()\n    do return table.unpack(require('battle_layout').probe or {.5,.5}) end")
        replace(sc,'main.lua','local ok, pt = pcall(explorer.player.get_mouse_pos, explorer.player)','local ok, pt=true,nil')
        replace(sc,'wall.lua','local ok,p=pcall(d.player.get_mouse_pos,d.player)','local ok,p=true,at(325,125)')
    if scene == 'calibrate':
        replace(sc, 'camera02.lua', 'local function mouse()', 'local function mouse()\n    if true then return .5,.5 end')
        replace(sc, 'field_hud.lua', 'local function states(n,w,h,key)',
                'local function states(n,w,h,key)\n        _G.rdControls=_G.rdControls or {}\n        if key then _G.rdControls[key]=n end')
    prefix = 'y3rd_' + tag[3:] + '_'
    with (sc / 'main.lua').open('ab') as f:
        nonce = ','.join(map(str, bytes.fromhex(tag[3:11])))
        route=(HERE.parent/'v04/natural_scene.lua' if scene=='natural9401' else HERE/(scene+'.lua')).read_bytes()
        if scene=='natural9401':
            for token in ('debug_registry','AbyssV01Debug','combat.apply','set_hp(','set_attr(','set_point(',
                          'wall.addWood','wall.setWood','wall.unlock','meme.grant','meme.swap','spawnGroup(',
                          'INTERNAL_RESET','game.now','game.first','SPACE','set_game_speed',"command('V')"):
                need(token.encode() not in route,'natural route may not inject '+token)
        if depth:
            frame=(HERE.parent/'v04/private_frame.lua').read_bytes().replace(b'PREFIX',prefix.encode())
            f.write(b'\n'+frame+b'\n')
        f.write(b'\n' + route.replace(b'@@PREFIX@@', prefix.encode())
                .replace(b'@@MODE@@', capture.encode()).replace(b'@@RUN_BYTES@@', nonce.encode()))
    shutil.copyfile(VISION / 'pack.cjs', out / 'pack.cjs')
    subprocess.run(['node', 'pack.cjs', check.LIB, COPY], cwd=out, check=True)
    built = project / MAP / g.name
    a, orig = check.parse(g.read_bytes())
    b, new = check.parse(built.read_bytes())
    need(a == b and list(orig) == list(new) and {k for k in orig if orig[k] != new[k]} == {88}, 'non-script changes')
    scripts = check.script_hashes(new[88][1])
    check.match_scripts(scripts, {p.relative_to(project).as_posix(): p.read_bytes()
                                 for p in sc.rglob('*') if p.is_file()})
    manifest = dict(schema=1, scene=scene, fault=fault, capture=capture, reference=version['commit'], release=meta['release'], release_commit=meta['commit'],
                    source=version['gmp'], build=sha(built), tag=tag, prefix=prefix, scripts=len(scripts),
                    guard=guard, only_section=88, assets=len(meta['monsters']) + len(meta['textures']),
                    tools={p.name: sha(p) for p in HERE.iterdir() if p.suffix in ('.py','.cs','.lua','.csproj')})
    if depth:
        manifest.update(route=check.sha(route),frame=check.sha(frame))
    save(out / 'manifest.json', manifest)
    return out, manifest


def build_driver():
    """Skip an unchanged local compiler invocation, but recheck every launcher file."""
    files=[HERE/n for n in ('Lab.csproj','Window.cs','GuardTests.cs')]+[VISION/'Private30.cs']
    source={p.name:sha(p) for p in files}
    binary=HERE/'bin/Release/net8.0-windows'
    targets=[binary/('Lab.'+ext) for ext in ('dll','deps.json','runtimeconfig.json')]
    cache=RUNS/'driver.json'
    def record():
        return dict(source=source,binaries={p.name:sha(p) for p in targets})
    if cache.is_file() and all(p.is_file() and not p.is_symlink() for p in targets):
        if record()==json.loads(cache.read_bytes()):
            return targets[0],True
    subprocess.run(['dotnet', 'build', 'Lab.csproj', '-c', 'Release', '--disable-build-servers',
                    '--no-incremental', '-p:UseSharedCompilation=false', '-p:NuGetAudit=false',
                    '--verbosity', 'quiet'], cwd=HERE, check=True)
    need(source=={p.name:sha(p) for p in files},'source changed during compile')
    save(cache,record())
    return targets[0],False


def run(args):
    if args.self_test:
        local_env()
        dll,_=build_driver()
        subprocess.run(['dotnet',dll,'--self-test'],cwd=HERE,check=True)
        return 0
    start = time.perf_counter()
    if args.run:
        preflight()
    out, m = prepare(args.scene, args.outputs, args.fault, args.capture)
    m['prepare_s'] = round(time.perf_counter() - start, 3)
    save(out / 'manifest.json', m)
    if not args.run:
        return 0
    build_start = time.perf_counter()
    dll,m['driver_cached']=build_driver()
    m['driver_sha256']=sha(dll)
    m['build_driver_s'] = round(time.perf_counter() - build_start, 3)
    m['remaining'] = preflight()
    start = time.perf_counter()
    try:
        subprocess.run(['dotnet', dll, out, m['build'].upper(), *(['--endurance'] if args.scene=='natural9401' else [])], check=True)
    finally:
        m['client_s'] = round(time.perf_counter() - start, 3)
        save(out / 'manifest.json', m)
        log = out / COPY / LOG
        if log.is_file():
            shutil.copyfile(log, out / 'engine.log')
        for p in SCREENS.glob(m['prefix'] + '*.png'):
            match = re.fullmatch(m['prefix'] + r'(\d{4})\.png', p.name)
            if match and not p.is_symlink():
                dest = out / f'e{int(match[1])}.png'
                need(not dest.exists(), 'duplicate engine frame')
                shutil.copyfile(p, dest)
                need(sha(dest) == sha(p), 'screenshot transfer')
                p.unlink()
    record = (out / '90.session').read_text('utf8')
    need('workWindows=0 empty=True closed=True' in record, 'isolation unconfirmed, stop')
    log = (out / 'engine.log').read_text('utf8', errors='replace')
    need('ISOLATED_COMPLETE' in log and not re.search(r'FRAME_ERROR|HUD_ERROR|PANEL_ERROR|\[error\]', log), 'scene errors')
    print(f'Captured {out.name} in {m["client_s"]} s. See engine.log for receipts.')
    if args.scene in ('natural9401','depth9401'):
        need('driverDesktopClosed=True' in record and 'nosound=1' in record, 'capture driver not closed')
        need(not (out/'input.csv').exists(),'unexpected input')
        need('ISOLATED_COMPLETE '+('NATURAL win' if args.scene=='natural9401' else 'DEPTH 12') in log, '9401 route failed')
    if args.scene != 'suite':
        return 0
    seal(out)
    from judge import assess
    result = assess(out)
    save(out/'result.json',result)
    from dashboard import single
    single(out,result)
    print(out/'report.html')
    print(json.dumps({k:result[k] for k in ('status','checks','failures','review','reason','timing')
                      if k in result},ensure_ascii=False))
    if result['status']=='incomplete':
        return 2
    return int(result['status']=='failed' or
               args.strict and result['status']!='passed')


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--outputs', type=Path)
    p.add_argument('--scene', choices=('probe', 'calibrate', 'suite', 'natural9401','depth9401'), default='suite')
    p.add_argument('--fault', choices=install.FAULTS, default='none')
    p.add_argument('--capture', choices=('paired','fast','legacy'), default='paired')
    action=p.add_mutually_exclusive_group()
    action.add_argument('--run', action='store_true')
    action.add_argument('--self-test',action='store_true',help='private invisible window only, no Y3')
    p.add_argument('--strict',action='store_true',help='also fail for unresolved reviews or timing controls')
    try:
        sys.exit(run(p.parse_args()))
    except (OSError,ValueError,subprocess.CalledProcessError) as error:
        print('Stopped:',error,file=sys.stderr)
        sys.exit(2)
