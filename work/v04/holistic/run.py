"""Run from work/v04. Each capture uses a new authorized private project."""
import json,os,re,subprocess,sys,shutil,uuid,hashlib
from pathlib import Path
here=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(here))
os.chdir(here)
os.environ.update(PYTHONUTF8='1',ABYSS_TEST_SILENT='1')
import biome
from gate_9804 import verify_run,inputs
out=biome.OUT
v=biome.V
raw=here/'private'
def run(*args):
    subprocess.run([sys.executable,'-B',*args],check=True)
def gate():
    checks=json.loads((out/'offline/checks.json').read_bytes())
    assert len(checks)==23 and not any(checks.values())
    if v:assert json.loads((out/'offline/inputs.json').read_bytes())==inputs()
def capture(name,dest):
    proof=json.loads((dest/'proof.json').read_bytes())
    for file,title in [('proof.json','.json'),('90.session','.session'),('window.csv','-window.csv'),('AbyssV02_90/maps/EntryMap/script/.log/lua_player01_test_account1.log','.log')]:
        shutil.copyfile(dest/file,out/(name+title))
    count={'tour':14,'grid':5}.get(name,1)
    for i in range(1,count+1):
        for s in 'ew':shutil.copyfile(dest/f'{s}{i}.png',out/f'{name}-{s}{i}.png')
    verify_run(out,name,count)
    (out/f'{name}.txt').write_text(dest.name)
    if name.startswith('bench'):
        line,=re.findall('LOAD_END count=30 frames=480 .*',(out/f'{name}.log').read_text('utf8'))
        print(v,name,line,flush=True)
def build(name,tag):
    gate()
    run('build.py',tag,'--outputs',biome.ROOT.parent/'outputs','--scene',name+'_scene.lua')
def play(name,tag):
    gate()
    before=set(raw.glob('p0_*'))
    run('capture_9804.py',tag)
    folder,=set(raw.glob('p0_*'))-before
    assert json.loads((folder/'proof.json').read_bytes())==json.loads((raw/f'{tag}.json').read_bytes())
    capture(name,folder)
def package():
    gate()
    import ship_9804 as ship
    ship.configure('9901')
    title=['','深渊晶窟','幽林苔石','沉渊圣殿'][v]
    base=biome.ROOT/'outputs'
    ship.VERSION=out.relative_to(base)/'Native-9901'
    ship.SHORTCUT=f'开始试玩-V0.20整体生态-{title}.lnk'
    native=base/ship.VERSION
    if not native.exists():
        scratch=raw/('release_'+uuid.uuid4().hex)
        scratch.mkdir()
        ship.build.build(biome.ROOT.parent/'outputs','9901',scratch=scratch)
        from candidate_9901 import documents
        for path in documents:
            (native/path).parent.mkdir(parents=True,exist_ok=True)
            shutil.copyfile(biome.ROOT/path,native/path)
        shutil.copytree(scratch/ship.PROJECT,native/ship.PROJECT)
        shutil.copyfile(here/'CampMix.cs',native/'CampMix.cs')
        manifest=json.loads((scratch/'9901.json').read_bytes())
        shutil.copytree(here/'samples',native/'samples')
        manifest.update(wav={p.name:ship.sha(p) for p in (native/'samples').glob('*.wav')},mix=ship.sha(native/'CampMix.cs'),biome=title)
        (native/'build.json').write_text(json.dumps(manifest,indent=2),'utf8')
    from proof import validate
    validate(native,out,ship.PROJECT)
    if not (base/ship.SHORTCUT).exists():
        script=(here/'shortcut_9804.ps1').read_text('utf8').replace('$version/Y3-Abyss-$code/Native-$Build',ship.VERSION.as_posix()).replace('开始试玩-$version$title$Build.lnk',ship.SHORTCUT).replace('$version $title · $Build','V0.20 '+title+' · $Build')
        ps=here/f'private/shortcut{v}.ps1'
        ps.write_text(script.replace('$PSScriptRoot/','$PSScriptRoot/../'),'utf8')
        subprocess.run([*ship.PS,'-File',ps,'-Outputs',base,'-Build','9901'],check=True)
    info=ship.report_shortcut(base)
    manifest=json.loads((native/'build.json').read_bytes())
    assert 'scene' not in manifest
    compiled=biome.source({p.name:p.read_bytes() for p in (here/'src').glob('*.lua')})
    assert manifest['source']=={k:hashlib.sha256(b).hexdigest() for k,b in compiled.items()}
    for name in ('tour','bench1','bench2'):
        proof=json.loads((out/(name+'.json')).read_bytes())
        assert all(proof[k]==manifest[k] for k in ('textures','monsters','source'))
    assert 'RunAsInvoker' in (native/'Play.cmd').read_text('ascii')
    assert (native/'QuitSession.ps1').read_text('utf8')==(here/'QuitSession.ps1').read_text('utf8').replace('AbyssV04_TEMPLATE',ship.PROJECT)
    ship.smoke(base,manifest,info,out/'cold')
if __name__=='__main__':
    for task in sys.argv[1:]:
        op,*args=task.split(':')
        {'build':build,'play':play,'package':package,'recover':lambda name,path:capture(name,raw/path)}[op](*args)
