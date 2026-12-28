"""Validate Native-9704 same-scene evidence before packaging."""
from pathlib import Path
import json, hashlib, subprocess, sys, shutil, re

HERE=Path(__file__).resolve().parent
REPORT=HERE.parents[1]/'outputs/V0.17/验真/9704'

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def check():
    plan=REPORT/'native-plan.json'
    subprocess.run([sys.executable,'-B',HERE.parent/'entity-pipeline/verify.py',
                    '--require-evidence',plan],check=True)
    for name in ('native','core','bench'):
        scene=json.loads((REPORT/(name+'.json')).read_bytes())
        assert scene['source']=={p.name:sha(p) for p in (HERE/'src').glob('*.lua')}
        assert scene['scene']==name+'_scene.lua' and scene['scene_sha256']==sha(HERE/scene['scene'])
    checks=json.loads((REPORT/'offline/checks.json').read_bytes())
    assert len(checks)>=21 and not any(checks.values())
    assert {'entity-pipeline','L1-b4','L2-foundation','L2-ecology','L2-replay','L2-combat_tests'}<=checks.keys()

def create():
    before=REPORT.parent/'9703'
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
    assert 'CORE END stage=lose marks=42' in c and 'MELEE_MISS' in c
    radius=float(re.search(r'NATIVE BODY key=520025 radius=([\d.]+)',n)[1])
    plan=dict(intent=dict(id='Native-9704',kind='monster',role='菌林守卫',
                          signal='进区警戒，命中前可躲，离区回巢',tags=['solid'],criteria={'radius_delta_max':.1}),
              tracks=dict(form={'footprint_radius':70},behavior={'collision_radius':radius},
                          feedback={'signal':'core-e6.png'}),
              native_review=dict(
                  goal=dict(observable='进区响应且可绕矿',counterexample='攻击期滑步或穿矿'),
                  evidence=dict(prototype='520025 collision_radius_2=0.70/0.445',sdk='unit.lua get_collision_radius / follow',
                                engine='api_get_unit_collision_radius / create_unit_command_follow',runtime=f'{radius} cm，警戒900，撤销2100'),
                  authority=dict(owner='attack_clock / tower 各自按来源唯一结算',duplicates='命中帧先消耗动作再扣血，禁原生普攻'),
                  sync=dict(scope='single',clock='Y3 逻辑帧，固定种子 17',sender='单人输入归属，私桌场景内部指令',replay='无多人重连或观战承诺'),
                  cleanup=dict(host='本局 world 与单位',exit='区域、订阅、运动器重开或结算清理',rollback='保留独立 Native-9703'),
                  comparison=dict(scene='种子 17 近营地，2K，原生探针与游戏场景分开执行',
                                  baseline='9703 原生空壳和 Lua 导航',native='原生警戒裸样本、Mover 与动态格读回',
                                  hybrid='原生碰撞与跟随，Lua 攻城分位、唯一命中和回巢门槛。合法 Modifier 模板通过后再替换增益层',
                                  decision='hybrid'),
                  proof={k:dict(path=f,sha256=sha(REPORT/f)) for k,f in [('baseline','baseline.log'),('native','native.log'),('hybrid','core.log')]}))
    expected={'520025':70,'520026':145,'520027':52,'520028':68,'520021':75}
    measured={key:float(value) for key,value in re.findall(r'NATIVE (?:BODY|WALL) key=(\d+) radius=([\d.]+)',n) if key in expected}
    plan['intent']['tags'].append('native_body')
    plan['intent']['criteria']['native_radii']=expected
    plan['tracks']['behavior']['native_bodies']=measured
    (REPORT/'native-plan.json').write_text(json.dumps(plan,ensure_ascii=False,indent=2),'utf8')
    check()
