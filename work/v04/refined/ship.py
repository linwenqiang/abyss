"""Stage a release from the tested source, verify all probe payloads and cold boot a copy."""
from run import *
import ship_9804 as ship,biome
from holistic.proof import same_payload
ship.TAG='10002'
ship.LABEL=ship.BOOT='V0.20'
ship.CODE='V020'
ship.VERSION=Path('V0.20/Y3-Abyss-V020/Native-10002')
ship.PROJECT='AbyssV020_10002'
ship.VISION=here/'private/vision10002'
ship.SHORTCUT='开始试玩-V0.20高精三生态与5500视距10002.lnk'
base=ship.ROOT/'outputs'
native=base/ship.VERSION
def environment(project,proof):
    mp=project/'maps/EntryMap'
    file,=mp.glob('*.gmp')
    assert sha(file)==proof['gmp']
    check=ship.build.check
    e=check.unpack(check.parse(file.read_bytes())[1][26])
    config=read(mp/'engineeffectdata.json')
    assert config['fog']['height_fog_color']['items']==e['fog']['height_fog_color']==biome.color
    # As in 9901, the unified build keeps native total_control at 1.0.
    # build.py only overrides grading on the standalone biome studies.
    for k,field,value in [('fog','height_fog_density',biome.fog),('color_grading','total_control',1.0),('bloom','bloom_strength',biome.bloom)]:
        assert e[k][field]==config[k][field]==value
    return e
def stage(rev):
    scratch=here/'private'/('native10002_'+rev)
    if not scratch.exists():
        scratch.mkdir()
        ship.build.build(ship.ROOT.parent/'outputs','10002',scratch=scratch)
    proof=read(scratch/'10002.json')
    assert proof['commit']==subprocess.check_output(['git','rev-parse','HEAD'],text=True).strip()
    tag='10002'+rev[1:]+'0'
    a=read(here/'private'/f'{tag}.json')
    staged=here/'private'/f'AbyssV020_{tag}'
    same_payload(a,staged,proof,scratch/ship.PROJECT)
    assert environment(staged,a)==environment(scratch/ship.PROJECT,proof)
    return scratch
def package(rev):
    gate(report)
    assert (report/rev/'coverage.json').is_file()
    metric=read(report/rev/'metrics.json')
    assert min(min(metric[k]['foot']) for k in 'ew')>0,'Contact regression: do not deploy'
    if not native.exists():
        scratch=stage(rev)
        proof=read(scratch/'10002.json')
        assert proof['gmp'] in (report/'offline/L0.log').read_text('utf8')
        shutil.copytree(scratch/ship.PROJECT,native/ship.PROJECT)
        shutil.copyfile(here/'CampMix.cs',native/'CampMix.cs')
        shutil.copytree(here/'samples',native/'samples')
        proof.update(wav={p.name:sha(p) for p in (native/'samples').glob('*.wav')},mix=sha(native/'CampMix.cs'))
        (native/'build.json').write_text(json.dumps(proof,indent=2),'utf8')
    proof=read(native/'build.json')
    assert len(proof['wav'])==40
    ref=environment(native/ship.PROJECT,proof)
    sessions=[]
    for name,count,i in [('wide',10,0),('fusion',29,1),('grid',5,2),('bench',1,3),('high',1,4)]:
        folder=report/rev
        verify_run(folder,name,count)
        ident=(folder/f'{name}.txt').read_text()
        assert ident not in sessions
        sessions.append(ident)
        raw=here/'private'/ident
        for file,original in [('.session','90.session'),('.log','AbyssV02_90/maps/EntryMap/script/.log/lua_player01_test_account1.log'),('-window.csv','window.csv')]:
            assert sha(folder/(name+file))==sha(raw/original)
        if name in ('bench','high'):print(name,timing((folder/(name+'.log')).read_text('utf8')))
        tag='10002'+rev[1:]+str(i)
        a=read(folder/f'{name}.json')
        assert a==read(here/'private'/ident/'proof.json')==read(here/'private'/f'{tag}.json')
        staged=here/'private'/f'AbyssV020_{tag}'
        same_payload(a,staged,proof,native/ship.PROJECT)
        assert ref==environment(staged,a)
    assert len(set(sessions))==5
    if not (base/ship.SHORTCUT).exists():
        script=(here/'shortcut_9804.ps1').read_text('utf8').replace('V0.18','V0.20').replace('V018','V020').replace('建造师War3模型占位','高精三生态与5500视距')
        ps=here/'private/shortcut10002.ps1'
        ps.write_text(script.replace('$PSScriptRoot/','$PSScriptRoot/../'),'utf8')
        subprocess.run([*ship.PS,'-File',ps,'-Outputs',base,'-Build','10002'],check=True)
    if not (native/'Play.cmd').exists():
        # Same build number and same launcher. The shortcut already points to this directory.
        for item in ('Play.cmd','QuitSession.ps1'):
            shutil.copyfile(here/'private/retired10002_r1'/item,native/item)
    proof,info=ship.check(base)
    assert 'RunAsInvoker' in (native/'Play.cmd').read_text('ascii')
    from startup import instrument
    ship.smoke(base,proof,info,report/'cold',early_capture=instrument)
if __name__=='__main__':(stage if '--stage' in sys.argv else package)(sys.argv[1])