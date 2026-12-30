"""Release 10007. Build from clean source and instrument only isolated copies."""
import json,os,runpy,shutil,sys
from contextlib import contextmanager
from pathlib import Path
from private_run import private_run,PRIVATE,plain
W=Path(__file__).resolve().parent
ROOT=W.parents[1]
OUT=ROOT/'outputs/V0.22/验真/10007'
os.environ.update(ABYSS_TEST_SILENT='1',__COMPAT_LAYER='RunAsInvoker',PYTHONUTF8='1')
assert 'ABYSS_KEEP_PRIVATE' not in os.environ and __debug__

@contextmanager
def stage():
    with private_run(smoke=True) as (tmp,_):
        owned=[]
        def take(rel,copy=True):
            dst=ROOT/rel
            if dst.exists():
                if copy: return
                raise FileExistsError(dst)
            dst.parent.mkdir(parents=True,exist_ok=True)
            if copy:
                src=ROOT.parent/rel
                plain(src)
                if src.is_dir():
                    for p in src.rglob('*'): plain(p)
                    shutil.copytree(src,dst)
                else: shutil.copyfile(src,dst)
            else: dst.mkdir()
            owned.append((dst,dst.stat()))
        try:
            take('work/v04/private/polished')
            take('work/v04/private/fusion')
            for name in ('outputs/V0.14/assets','work/v04/samples'):
                if not (ROOT/name).exists():take(name,False)
            yield tmp
        finally:
            for i,(p,stat) in enumerate(owned):
                plain(p)
                if not os.path.samestat(stat,p.stat()):raise RuntimeError(p)
                p.rename(tmp/('borrowed'+str(i)))


def early(name,text):
    if name=='Window.cs':
        return text.replace('TickCount64+350','TickCount64+25')
    if name=='Private30.cs':
        # Validate the same isolated HWND even before READY. Keep the launch verdict gated.
        text=text.replace('if(text.Contains("READY round=")){','{')
        text=text.replace('if(readyMs<0)readyMs=', 'if(text.Contains("READY round=") && readyMs<0)readyMs=')
        text=text.replace('if(clock.ElapsedMilliseconds-readyMs>=5500','if(readyMs>=0 && clock.ElapsedMilliseconds-readyMs>=5500')
        text=text.replace('Thread.Sleep(movie.Recording ? 0 : 60);','Thread.Sleep(movie.Recording ? 0 : 10);')
    return text

def bench(ship,proof,label):
    from private_scene import instrument
    from build import MAP,check,repack
    from idle_y3 import wait_idle
    tag='22007'
    with private_run(smoke=True) as (tmp,_):
        root=tmp/('AbyssV022_'+tag)
        shutil.copytree(ROOT/'outputs'/ship.VERSION/ship.PROJECT,root)
        sc=root/MAP/'script'
        files={p.name:p.read_bytes() for p in sc.glob('*.lua')}
        assert proof['source']=={k:check.sha(d) for k,d in files.items()}
        q=dict(proof,route='5500')
        instrument(files,W/'bench_scene.lua',q)
        for k,d in files.items():(sc/k).write_bytes(d)
        gmp,=(root/MAP).glob('*.gmp')
        assert check.sha(gmp.read_bytes())==proof['gmp']
        old=check.parse(gmp.read_bytes())[1]
        repack(root,gmp)
        new=check.parse(gmp.read_bytes())[1]
        assert [k for k in old if old[k]!=new[k]]==[88]
        q['gmp']=check.sha(gmp.read_bytes())
        (tmp/(tag+'.json')).write_text(json.dumps(q,indent=2),'utf8')
        sys.argv=['capture_9804.py',tag]
        wait_idle()
        folder=runpy.run_path(str(W/'capture_9804.py'),init_globals={'owned_build':tmp})['evidence_dir']
        out=OUT/label
        out.mkdir()
        for p in [folder/'90.session',folder/'e1.png',folder/'w1.png',folder/'AbyssV02_90'/MAP/'script/.log/lua_player01_test_account1.log']:
            shutil.copyfile(p,out/p.name)
        log=(out/'lua_player01_test_account1.log').read_text('utf8')
        assert 'LENS nominal=5500' in log and 'pitch=81' in log and 'BENCH zoom=5500' in log
        print(label,next(line for line in log.splitlines() if 'LOAD_END count=30 frames=480' in line),flush=True)

def run(jobs):
    os.chdir(W)
    with stage():
        import ship_9804 as ship
        ship.configure('10007')
        from soundbank import ensure_bank
        ensure_bank()
        for job in jobs:
            if job=='offline':
                import verify_9804 as v
                v.asset_root=ROOT.parent
                v.source=v.asset_root/'outputs'
                v.sdk=v.source/'V0.3/Y3-Abyss-V03/Native-6612/AbyssV03_6612/maps/EntryMap/script'
                os.environ.update(ABYSS_EEL_SOURCE=str(v.source/'V0.17/Y3-Abyss-V017/Native-9704/AbyssV017_9704/custom/Char/134218397'),PYTHONIOENCODING='utf-8')
                with private_run(smoke=True) as (tmp,_):
                    v.legacy=tmp/'legacy/管理/工程复验.py'
                    fixtures=PRIVATE/'verify-fixtures'
                    fixtures.mkdir()
                    try:
                        archive=ROOT.parent/'work/v04/private/runs'
                        mapping=archive/'hybrid.json'
                        shutil.copyfile(mapping,fixtures/'hybrid.json')
                        for name in ['hybrid',*(v['tag'] for v in json.loads(mapping.read_bytes()).values())]:
                            assert Path(name).name==name
                            shutil.copytree(archive/name,fixtures/name)
                        v.offline('10007',OUT)
                    finally:
                        fixtures.rename(tmp/'verify-fixtures')
            elif job=='package':
                with private_run(smoke=True) as (tmp,_):
                    ship.package(ROOT/'outputs',ROOT.parent/'outputs',tmp)
                ship.check(ROOT/'outputs')
            else:
                proof,info=ship.check(ROOT/'outputs')
                if job=='cold':
                    from idle_y3 import wait_idle
                    wait_idle()
                    with private_run(smoke=True) as (tmp,_):
                        ship.VISION=tmp/'vision'
                        ship.smoke(ROOT/'outputs',proof,info,OUT/'cold',early_capture=early)
                else:
                    assert job in ('bench1','bench2','bench3','bench4')
                    bench(ship,proof,job)

if __name__=='__main__':
    try:run(sys.argv[1:])
    finally:
        if PRIVATE.exists() and not any(PRIVATE.iterdir()):PRIVATE.rmdir()
