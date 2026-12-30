"""Stage a release from the tested source, verify all probe payloads and cold boot a copy."""
from run import *
import ship_9804 as ship,biome
from holistic.proof import same_payload
ship.TAG='10001'
ship.LABEL=ship.BOOT='V0.20'
ship.CODE='V020'
ship.VERSION=Path('V0.20/Y3-Abyss-V020/Native-10001')
ship.PROJECT='AbyssV020_10001'
ship.VISION=here/'private/vision10001'
ship.SHORTCUT='开始试玩-V0.20三生态融合大世界10001.lnk'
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
    scratch=here/'private'/('native10001_'+rev)
    if not scratch.exists():
        scratch.mkdir()
        ship.build.build(ship.ROOT.parent/'outputs','10001',scratch=scratch)
    proof=read(scratch/'10001.json')
    assert proof['commit']==subprocess.check_output(['git','rev-parse','HEAD'],text=True).strip()
    tag='10001'+rev[1:]+'0'
    a=read(here/'private'/f'{tag}.json')
    staged=here/'private'/f'AbyssV020_{tag}'
    same_payload(a,staged,proof,scratch/ship.PROJECT)
    assert environment(staged,a)==environment(scratch/ship.PROJECT,proof)
    return scratch
def package(rev):
    gate(report)
    cov=read(report/rev/'coverage.json')
    assert cov['bad']==0 and not any(cov['still'])
    assert len(read(report/rev/'series.json'))==3
    for i in range(1,4):assert passed((report/rev/f'bench{i}.log').read_text('utf8'))
    for s in 'ew':
        m=read(report/rev/'metrics.json')[s]
        assert min(m['foot']+m['removed'])>0
    if not native.exists():
        scratch=stage(rev)
        proof=read(scratch/'10001.json')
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
    for name,count,i in [('fusion',29,0),('grid',5,1),('bench1',1,2),('bench2',1,2),('bench3',1,2)]:
        folder=report/rev
        verify_run(folder,name,count)
        ident=(folder/f'{name}.txt').read_text()
        assert ident not in sessions
        sessions.append(ident)
        raw=evidence_path(ident)
        for file,original in [('.session','90.session'),('.log','AbyssV02_90/maps/EntryMap/script/.log/lua_player01_test_account1.log'),('-window.csv','window.csv')]:
            assert sha(folder/(name+file))==sha(raw/original)
        if name.startswith('bench'):assert passed((folder/(name+'.log')).read_text('utf8'))
        tag='10001'+rev[1:]+str(i)
        a=read(folder/f'{name}.json')
        assert a==read(evidence_path(ident)/'proof.json')==read(here/'private'/f'{tag}.json')
        staged=here/'private'/f'AbyssV020_{tag}'
        same_payload(a,staged,proof,native/ship.PROJECT)
        assert ref==environment(staged,a)
    assert sessions[-3:]==read(folder/'series.json')
    if not (base/ship.SHORTCUT).exists():
        script=(here/'shortcut_9804.ps1').read_text('utf8').replace('V0.18','V0.20').replace('V018','V020').replace('建造师War3模型占位','三生态融合大世界')
        ps=here/'private/shortcut10001.ps1'
        ps.write_text(script.replace('$PSScriptRoot/','$PSScriptRoot/../'),'utf8')
        subprocess.run([*ship.PS,'-File',ps,'-Outputs',base,'-Build','10001'],check=True)
    proof,info=ship.check(base)
    assert 'RunAsInvoker' in (native/'Play.cmd').read_text('ascii')
    ship.smoke(base,proof,info,report/'cold')
if __name__=='__main__':(stage if '--stage' in sys.argv else package)(sys.argv[1])