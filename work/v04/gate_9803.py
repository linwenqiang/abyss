"""Validate Native-9803 same-scene evidence before packaging."""
from pathlib import Path
import json, hashlib, subprocess, sys, shutil, re

HERE=Path(__file__).resolve().parent
REPORT=HERE.parents[1]/'outputs/V0.18/验真/9803'

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def inputs():
    files=[*HERE.glob('*.py'),*HERE.glob('*.lua'),*(HERE/'src').glob('*.lua'),*HERE.glob('*.ps1')]
    return {p.relative_to(HERE).as_posix():sha(p) for p in files if p.name not in ('report_9803.py','ship_9803.py','gate_9803.py')}


def verify_run(folder,name,count):
    from PIL import Image,ImageStat
    session=(folder/f'{name}.session').read_text('utf8')
    assert all(k in session for k in ['-nosound','lua_abyss_silent=1','ABYSS_TEST_SILENT=1','input=internal-scene-only',
                                      'workWindows=0 empty=True closed=True','PCM silent state=played'])
    log=(folder/f'{name}.log').read_text('utf8')
    assert 'ISOLATED_COMPLETE' in log and 'AUDIO_OFF' in log and not re.search(r'FRAME_ERROR|HUD_ERROR|stack traceback|\[\s*error\s*\]',log,re.I)
    for i in range(1,count+1):
        assert f'P0SIZE {i} 2560 1440' in log
        for source in 'ew':
            with Image.open(folder/f'{name}-{source}{i}.png') as im:
                assert im.size==(2560,1440) and max(ImageStat.Stat(im).stddev)>8


def check():
    plan=REPORT/'native-plan.json'
    subprocess.run([sys.executable,'-B',HERE.parent/'entity-pipeline/verify.py',
                    '--require-evidence',plan],check=True)
    for name in ('grid','home','native','core','bench','frontier','aggro','relock'):
        scene=json.loads((REPORT/(name+'.json')).read_bytes())
        assert scene['source']=={p.name:sha(p) for p in (HERE/'src').glob('*.lua')}
        assert scene['scene']==name+'_scene.lua' and scene['scene_sha256']==sha(HERE/scene['scene'])
        assert scene['frame_sha256']==sha(HERE/'private_frame.lua')
        count={'home':3,'grid':5,'core':7,'native':5,'bench':1,'frontier':11,'aggro':3,'relock':4}[name]
        verify_run(REPORT,name,count)
        pairs=json.loads((REPORT/f'{name}-pairs.json').read_bytes())
        assert len(pairs)==count
        for i,pair in enumerate(pairs,1):
            assert int(pair['shot'][0])==i and int(pair['window'][1])==pair['ordinal']
            for source in 'ew':
                assert sha(REPORT/f'{name}-{source}{i}.png')==pair[source]
    verify_run(REPORT,'baseline',5)
    old=json.loads((REPORT.parents[1]/'Y3-Abyss-V018/Native-9802/build.json').read_bytes())
    baseline=json.loads((REPORT/'baseline.json').read_bytes())
    assert old['source']==baseline['source'] and baseline['scene_sha256']==sha(HERE/'grid_scene.lua')
    for i,pair in enumerate(json.loads((REPORT/'baseline-pairs.json').read_bytes()),1):
        for source in 'ew':
            assert sha(REPORT/f'baseline-{source}{i}.png')==pair[source]
    g=(REPORT/'grid.log').read_text('utf8')
    assert re.findall(r'GRID shot=\d x=(-?\d+) y=125 mask=(\w+)',g)==[('-75','GGGGGGGGG'),('25','RRRGGGGGG'),('75','GGGGGGGGG')]
    assert g.count('radius=0.0 scale=1.5000')==3 and 'GRID right clean wood=7' in g and 'GRID escape clean' in g
    from PIL import Image
    # Seed 17, fixed camera at (-75,125), 2560x1440. Check both rendered
    # surfaces independently of the Lua mask, sampling the nine cell centres.
    for source in 'ew':
        for i,(cx,mask) in enumerate([(1280,'GGGGGGGGG'),(1334,'RRRGGGGGG'),(1362,'GGGGGGGGG')],1):
            with Image.open(REPORT/f'grid-{source}{i}.png') as image:
                colors=[image.getpixel((x,y)) for x in (cx-27,cx,cx+27) for y in (695,720,745)]
                assert ''.join('G' if g-r>70 else 'R' if r-g>70 else '?' for r,g,*_ in colors)==mask
    rows=re.findall(r'SCALE name=(\w+) n=(\d+) min=(\S+) max=(\S+) variance=(\S+) writes=(\d+) radius=([\d.]+)\.\.([\d.]+)',g)
    names={r[0] for r in rows}
    assert {'ghost','base','form1','form2','form3','fin','boss','hero'}<=names
    assert sum(s.startswith(('wood','ore')) for s in names)==24 and sum(s.startswith('wild') for s in names)==15
    for name,n,lo,hi,var,w,a,b in rows:
        assert int(n)>=(30 if name=='ghost' else 210) and lo==hi and float(var)==0 and w=='1' and a==b,name
        if name=='base' or name.startswith('form'): assert float(a)==75 and float(lo)==1.5
    route=(HERE/'home_scene.lua').read_text('utf8')
    assert not any(key in route for key in ('addWood','setWood','credit(','tech.collect','meme.grant','build.free','unlock('))
    home=(REPORT/'home.log').read_text('utf8')
    assert 'HOME gathered wood=34 ore=0' in home and 'HOME research wood=15 ore=0 built=1' in home
    assert 'HOME forms=3 wood=1 ore=0' in home and 'ISOLATED_COMPLETE HOME' in home
    assert sum(map(int,re.findall(r'\[Grove\] HAND \+(\d+)',home)))==26
    assert not re.search(r'ore=[1-9]|\[Crystal\] HAND',home)
    for i in range(1,4):
        assert home.count(f'action=STUDY{i} ')==2+(i==1) and f'action=FORM{i} ' in home
    ag=(REPORT/'aggro.log').read_text('utf8')
    hit=re.search(r'HIT round=1 t=([0-9.]+) source=(\d+) .*?after=0 lethal=true',ag)
    march=re.search(r'MARCH t=([0-9.]+) actor='+hit[2]+' goal=hero x=1000.0 y=825.0',ag)
    assert 0<=float(march[1])-float(hit[1])<=1
    assert 'AGGRO bait=-375,325' in ag
    dt,moved,d,last=map(float,re.search(r'AGGRO after dt=([0-9.]+) moved=([0-9.]+) displacement=([0-9.]+) last=([0-9.]+)',ag).groups())
    assert 3<=dt<3.05 and 0<moved<=1 and d>300 and last>100
    edge=(REPORT/'relock.log').read_text('utf8')
    assert 'dismantle before target=1' in edge and 'dismantle removed hp=144.0 prior=true' in edge
    assert 'dismantle after target=nil marching=hero moving=true' in edge
    assert 'MELEE_START source=' in edge and 'skill=false attack=true' in edge
    assert float(re.search(r'RELOCK contact gap=([0-9.]+)',edge)[1])<425
    assert re.search(r'RECOVER order=2 asset=1.*?MARCH t=[0-9.]+ actor=\d+ goal=hero',edge,re.S)
    assert 'evolve form=1 same=true locked=false victim=nil seq=1' in edge
    assert 'evolve after target=1 expected=1' in edge and 'max=432.0 seq=2' in edge
    assert 'HIT round=2' in edge and 'seq=2 target=1 before=432' in edge
    f=(REPORT/'frontier.log').read_text('utf8')
    assert re.search(r'action=TRADE wood=62 ore=0 msg=兑换活木 \+48',f) and 'STARVE keys=' in f and 'denied=true' in f and 'ISOLATED_COMPLETE FRONTIER' in f
    assert re.findall(r'HATCH round=(\d+)',f)==['1','2','3']
    assert re.findall(r'BREACH done=(\d+) denied=false',f)==['1','2','3']
    assert 'FORCED_FINISH' not in f and 'result=win' in f
    # A ranged defence may intercept all three waves. Require each boss to
    # approach and take damage, plus actual structure hits in the two bait runs.
    waves={}
    for boss,hp,gap in re.findall(r'ADVANCE .*?boss=(\d+) hp=(\d+) gap=([\d.]+)',f):
        waves.setdefault(boss,[]).append((int(hp),float(gap)))
    assert len(waves)==3
    for samples in waves.values():
        assert samples[0][1]>3000 and samples[-1][1]<600 and samples[-1][0]<samples[0][0]
    assert 'HIT round=1' in ag and 'HIT round=2' in edge
    assert 'FRONTIER frame=6 wood=11 ore=0 done=0 forms=3 distance=4200' in f
    assert all('action=FORM'+str(i) in f for i in range(1,4))
    assert '[Crystal] HAND' in f and '[Grove] HAND' in f
    assert 29<=float(re.search(r'LOAD_END count=30 frames=480 hz=([\d.]+)',(REPORT/'bench.log').read_text('utf8'))[1])<=31
    checks=json.loads((REPORT/'offline/checks.json').read_bytes())
    assert inputs()==json.loads((REPORT/'offline/inputs.json').read_bytes())
    assert set(checks)==set('''L0 L1-insert L1-legacy L1-evidence L1-quit L2-depth L2-fx L1-slices_test L1-panel_test
        L1-edge_test L1-preferences L2-combat_tests L2-replay entity-pipeline merge-gate y3-verify L1-b4 L1-polish L1-aggro
        L1-mix L2-foundation L2-frontier L2-ecology'''.split()) and not any(checks.values())
    assert {'entity-pipeline','L1-b4','L2-foundation','L2-ecology','L2-replay','L2-combat_tests'}<=checks.keys()

def create():
    n=(REPORT/'native.log').read_text('utf8')
    c=(REPORT/'core.log').read_text('utf8')
    b=(REPORT/'baseline.log').read_text('utf8')
    assert b.count('mask=legacy')==3
    for name in ['base','wood1','ore23','boss','fin']:
        match=re.search(r'SCALE name='+name+r' .*?variance=(\S+) writes=(\d+)',b)
        assert float(match[1])>0 and int(match[2])>1
    assert 'NATIVE WALL key=520021 radius=75.0 cells=9' in n
    assert 'NATIVE AUTO delta=' in n and 'NATIVE MOVED delta=200.0 released=true' in n
    assert 'NATIVE MODIFIER reserved=970401 ok=true attached=false' in n
    assert 'AREA_EVENT group=2 enter=true' in n and 'AREA_EVENT group=2 enter=false' in n
    assert 'command=true state=CHASE' in n and 'command=false state=RETURN_HOME' in n
    assert 'NATIVE HOME active=false' in n
    assert 'NATIVE SLOW before=270.0 after=200.0 base=270.0' in n
    assert 'NATIVE RESTORE speed=270.0' in n
    assert 'AREA_CLEAR count=7' in n and n.count('AREA_CREATE count=7')==2
    assert 'NATIVE DEMOLISH gone=true occupied=false' in n
    near,through=[float(x) for x in re.findall(r'NATIVE CROSS through=\w+ min=([\d.]+) end=0.0',n)]
    assert near>125 and through<25
    assert re.search(r'NATIVE TOWER start=.*hp=68.0',n) and re.search(r'NATIVE TOWER retry=.*hp=68.0',n)
    assert re.search(r'NATIVE TOWER hit=.*hp=53.0',n)
    assert 'CORE END stage=lose marks=41' in c and 'MELEE_MISS' in c
    radius=float(re.search(r'NATIVE WALL key=520021 radius=([\d.]+)',n)[1])
    plan=dict(intent=dict(id='Native-9803',kind='construct',role='基础构筑、三向升阶与预览虚影',
                          signal='三乘三吸附占格，重叠一列时三格转红',tags=['solid'],criteria={'radius_delta_max':.1}),
              tracks=dict(form={'footprint_radius':75},behavior={'collision_radius':radius},
                          feedback={'signal':'grid-e2.png'}),
              native_review=dict(
                  goal=dict(observable='逐格显示碰撞，贴边可建，换模、受击半径恒定',counterexample='重叠一列仍全绿、虚影占格、呼吸改变碰撞'),
                  evidence=dict(prototype='520025 collision_radius_2=0.70/0.445，520033 聚集核 0.70/0.565，520026 首领，520021 原位换模，520034 预览零碰撞',sdk='gameapi7.lua build pointer，unit.lua get_collision_radius / follow',
                                engine='api_get_unit_collision_radius / create_unit_command_follow',runtime=f'{radius} cm，九格，虚影半径零'),
                  authority=dict(owner='attack_clock 与 tower 单次命中，convergence.kill 消费轮次，research 按前置扣活木，晶髓只兑换',duplicates='命中帧先消耗动作再扣血，禁原生普攻'),
                  sync=dict(scope='single',clock='Y3 逻辑帧，固定种子 17',sender='单人输入归属，私桌场景内部指令',replay='无多人重连或观战承诺'),
                  cleanup=dict(host='本局 world 与单位',exit='区域、订阅、运动器重开或结算清理',rollback='保留独立 Native-9802'),
                  comparison=dict(scene='种子 17 近营地，2K，原生探针与游戏场景分开执行',
                                  baseline='9802 点状标记、动态缩放',native='原生警戒裸样本、Mover 与动态格读回',
                                  hybrid='原生碰撞与独立零碰撞虚影，按提交掩码投影九格，实体只写初始尺寸',
                                  decision='hybrid'),
                  proof={k:dict(path=f,sha256=sha(REPORT/f)) for k,f in [('baseline','baseline.log'),('native','native.log'),('hybrid','grid.log')]}))
    expected={'520025':70,'520026':145,'520027':52,'520028':68,'520021':75}
    measured={key:float(value) for key,value in re.findall(r'NATIVE (?:BODY|WALL) key=(\d+) radius=([\d.]+)',n) if key in expected}
    f=(REPORT/'frontier.log').read_text('utf8')
    measured['520033']=float(re.search(r'SOURCE keys=\w+ radius=([\d.]+)',f)[1])
    expected['520033']=70
    plan['intent']['tags'].append('native_body')
    plan['intent']['criteria']['native_radii']=expected
    plan['tracks']['behavior']['native_bodies']=measured
    (REPORT/'native-plan.json').write_text(json.dumps(plan,ensure_ascii=False,indent=2),'utf8')
    check()
