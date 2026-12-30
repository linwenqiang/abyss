"""Repackage the approved native build and sample its real cold start in a disposable private desktop."""
from ship import *
from startup import instrument
from tempfile import TemporaryDirectory

out=report/'release5500'
stageDir=here/'stage/release5500'
archive=here/'stage/previous10002'
def prepare():
    proof=read(stageDir/'10002.json')
    assert proof['source']=={p.name:sha(p) for p in (here/'src').glob('*.lua')}
    environment(stageDir/ship.PROJECT,proof)
    for f in ['Play.cmd','QuitSession.ps1']:
        shutil.copyfile(native/f,stageDir/f)
    shutil.copytree(here/'samples',stageDir/'samples',dirs_exist_ok=True)
    shutil.copyfile(here/'CampMix.cs',stageDir/'CampMix.cs')
    proof.update(wav={p.name:sha(p) for p in (stageDir/'samples').glob('*.wav')},mix=sha(stageDir/'CampMix.cs'))
    assert len(proof['wav'])==40 and not list((stageDir/ship.PROJECT).rglob('abyss_v04_camera_*.json'))
    sys.path.insert(0,str(here.parent/'merge-gate'))
    from verify_release_gate import repository
    xml='custom/CustomImportRepo.local/resource.repository'
    before=read(native/'build.json')['monsters']
    assert before.keys()==proof['monsters'].keys()
    assert all(before[k]==v for k,v in proof['monsters'].items() if k!=xml)
    # Different builds stamp the UI import time. Production must match the new XML byte for byte.
    frozen=here/'private/native10002_r3'/ship.PROJECT/xml
    assert sha(frozen)==before[xml]
    def prior_payload(path):
        container,items=repository(path)
        return container,re.sub(r"\('CreationTime', \(\), '\d+',", "('CreationTime', (), '',",repr(sorted(items.items())))
    assert prior_payload(frozen)==prior_payload(stageDir/ship.PROJECT/xml)
    (stageDir/'build.json').write_text(json.dumps(proof,indent=2),'utf8')
    assert native.resolve()==native and not archive.exists()
    assert not any(p.is_symlink() or p.is_junction() for p in [native,*native.rglob('*')])
    native.rename(archive)
    try:
        native.mkdir()
        for name in (ship.PROJECT,'Play.cmd','QuitSession.ps1','samples','CampMix.cs','build.json'):
            (stageDir/name).rename(native/name)
        ship.check(base)
    except Exception:
        if native.exists():native.rename(stageDir/'incomplete')
        archive.rename(native)
        raise

def cold():
    gate(out)
    assert read(out/'offline/inputs.json')==inputs()
    proof,info=ship.check(base)
    assert proof['gmp'] in (out/'offline/L0.log').read_text('utf8')
    dest=out/'cold'
    with TemporaryDirectory(prefix='p0_',dir=here/'private') as tmp:
        folder=Path(tmp)
        ship.smoke(base,proof,info,dest,early_capture=instrument,session=folder)
        log=(dest/'engine.log').read_text('utf8')
        assert 'LOAD seq=0 distance=5500' in log and 'LENS nominal=5500 eye=3470' in log
        assert re.search(r'RESET x=.* distance=3400',log)
        assert log.count('HUD_COMMITTED f8=false')==1
        subprocess.run([sys.executable,'-B',here/'refined/filmstrip.py',dest],check=True)
    assert not folder.exists()
    print('PASS 5500 eye 3470, READY, F8 hidden, temporary copy reclaimed')
if __name__=='__main__':
    for command in sys.argv[1:]:{'prepare':prepare,'cold':cold}[command]()