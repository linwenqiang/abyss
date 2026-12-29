"""Validate Native-9801 same-scene evidence before packaging."""
from pathlib import Path
import json, hashlib, subprocess, sys, shutil, re

HERE=Path(__file__).resolve().parent
REPORT=HERE.parents[1]/'outputs/V0.18/验真/9801'

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def inputs():
    files=[*HERE.glob('*.py'),*HERE.glob('*.lua'),*(HERE/'src').glob('*.lua'),*HERE.glob('*.ps1')]
    return {p.relative_to(HERE).as_posix():sha(p) for p in files if p.name not in ('report_9801.py','ship_9801.py','gate_9801.py')}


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
    for name in ('native','core','bench','frontier'):
        scene=json.loads((REPORT/(name+'.json')).read_bytes())
        assert scene['source']=={p.name:sha(p) for p in (HERE/'src').glob('*.lua')}
        assert scene['scene']==name+'_scene.lua' and scene['scene_sha256']==sha(HERE/scene['scene'])
        assert scene['frame_sha256']==sha(HERE/'private_frame.lua')
        count={'core':7,'native':5,'bench':1,'frontier':11}[name]
        verify_run(REPORT,name,count)
        pairs=json.loads((REPORT/f'{name}-pairs.json').read_bytes())
        assert len(pairs)==count
        for i,pair in enumerate(pairs,1):
            assert int(pair['shot'][0])==i and int(pair['window'][1])==pair['ordinal']
            for source in 'ew':
                assert sha(REPORT/f'{name}-{source}{i}.png')==pair[source]
    verify_run(REPORT/'reference','core',7)
    f=(REPORT/'frontier.log').read_text('utf8')
    assert 'STARVE keys=' in f and 'denied=true' in f and 'ISOLATED_COMPLETE FRONTIER' in f
    assert re.findall(r'HATCH round=(\d+)',f)==['1','2','3']
    assert re.findall(r'BREACH done=(\d+) denied=false',f)==['1','2','3']
    assert 'FORCED_FINISH' not in f and 'HIT round=2' in f and 'result=win' in f
    assert 'FRONTIER frame=6 wood=11 ore=0 done=0 forms=3 distance=4200' in f
    assert all('action=FORM'+str(i) in f for i in range(1,4))
    assert '[Crystal] HAND' in f and '[Grove] HAND' in f
    assert 29<=float(re.search(r'LOAD_END count=30 frames=480 hz=([\d.]+)',(REPORT/'bench.log').read_text('utf8'))[1])<=31
    checks=json.loads((REPORT/'offline/checks.json').read_bytes())
    assert inputs()==json.loads((REPORT/'offline/inputs.json').read_bytes())
    assert set(checks)==set('''L0 L1-insert L1-legacy L1-evidence L1-quit L2-depth L2-fx L1-slices_test L1-panel_test
        L1-edge_test L1-preferences L2-combat_tests L2-replay entity-pipeline merge-gate y3-verify L1-b4 L1-polish
        L1-mix L2-foundation L2-frontier L2-ecology'''.split()) and not any(checks.values())
    assert {'entity-pipeline','L1-b4','L2-foundation','L2-ecology','L2-replay','L2-combat_tests'}<=checks.keys()

def create():
    before=REPORT/'reference'
    shutil.copyfile(before/'core.log',REPORT/'baseline.log')
    shutil.copyfile(before/'core-e1.png',REPORT/'before.png')
    n=(REPORT/'native.log').read_text('utf8')
    c=(REPORT/'core.log').read_text('utf8')
    b=(REPORT/'baseline.log').read_text('utf8')
    assert 'CORE ROUTE' in b and 'CORE END stage=lose marks=42' in b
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
    radius=float(re.search(r'NATIVE BODY key=520025 radius=([\d.]+)',n)[1])
    plan=dict(intent=dict(id='Native-9801',kind='monster',role='生态守卫、聚集核与首领潮',
                          signal='进区警戒，命中前可躲，离区回巢',tags=['solid'],criteria={'radius_delta_max':.1}),
              tracks=dict(form={'footprint_radius':70},behavior={'collision_radius':radius},
                          feedback={'signal':'core-e6.png'}),
              native_review=dict(
                  goal=dict(observable='进区响应、断粮减词条、破核跳潮、三次斩杀胜利',counterexample='死亡重复计奖、穿矿、越过防线'),
                  evidence=dict(prototype='520025 collision_radius_2=0.70/0.445，520033 聚集核 0.70/0.565，520026 首领，520021 原位换模',sdk='unit.lua get_collision_radius / follow',
                                engine='api_get_unit_collision_radius / create_unit_command_follow',runtime=f'{radius} cm，警戒900，撤销2100'),
                  authority=dict(owner='attack_clock 与 tower 单次命中，convergence.kill 消费轮次，research 扣晶髓',duplicates='命中帧先消耗动作再扣血，禁原生普攻'),
                  sync=dict(scope='single',clock='Y3 逻辑帧，固定种子 17',sender='单人输入归属，私桌场景内部指令',replay='无多人重连或观战承诺'),
                  cleanup=dict(host='本局 world 与单位',exit='区域、订阅、运动器重开或结算清理',rollback='保留独立 Native-9704'),
                  comparison=dict(scene='种子 17 近营地，2K，原生探针与游戏场景分开执行',
                                  baseline='9704 固定母脉首领、富矿计木，原生碰撞加 Lua 导航',native='原生警戒裸样本、Mover 与动态格读回',
                                  hybrid='原生碰撞与跟随，Lua 攻城分位、唯一命中和回巢门槛。合法 Modifier 模板通过后再替换增益层',
                                  decision='hybrid'),
                  proof={k:dict(path=f,sha256=sha(REPORT/f)) for k,f in [('baseline','baseline.log'),('native','native.log'),('hybrid','core.log')]}))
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
