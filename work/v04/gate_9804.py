"""Validate Native-9804 same-scene evidence before packaging."""
from pathlib import Path
import json, hashlib, subprocess, sys, shutil, re

HERE=Path(__file__).resolve().parent
REPORT=HERE.parents[1]/'outputs/V0.18/验真/9804'

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def inputs():
    files=[*HERE.glob('*.py'),*HERE.glob('*.lua'),*(HERE/'src').glob('*.lua'),*HERE.glob('*.ps1')]
    return {p.relative_to(HERE).as_posix():sha(p) for p in files if p.name not in ('report_9804.py','ship_9804.py','gate_9804.py')}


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
    for name in ('drag','grid','model','home','native','core','bench','frontier','aggro','relock'):
        scene=json.loads((REPORT/(name+'.json')).read_bytes())
        assert scene['source']=={p.name:sha(p) for p in (HERE/'src').glob('*.lua')}
        assert scene['scene']==name+'_scene.lua' and scene['scene_sha256']==sha(HERE/scene['scene'])
        assert scene['frame_sha256']==sha(HERE/'private_frame.lua')
        count={'drag':5,'home':3,'model':8,'grid':5,'core':7,'native':5,'bench':1,'frontier':11,'aggro':3,'relock':4}[name]
        verify_run(REPORT,name,count)
        pairs=json.loads((REPORT/f'{name}-pairs.json').read_bytes())
        assert len(pairs)==count
        for i,pair in enumerate(pairs,1):
            assert int(pair['shot'][0])==i and int(pair['window'][1])==pair['ordinal']
            for source in 'ew':
                assert sha(REPORT/f'{name}-{source}{i}.png')==pair[source]
    verify_run(REPORT,'baseline',8)
    old=json.loads((REPORT.parents[1]/'Y3-Abyss-V018/Native-9803/build.json').read_bytes())
    baseline=json.loads((REPORT/'baseline.json').read_bytes())
    assert old['source']==baseline['source'] and baseline['scene_sha256']==sha(HERE/'model_scene.lua')
    for i,pair in enumerate(json.loads((REPORT/'baseline-pairs.json').read_bytes()),1):
        for source in 'ew':
            assert sha(REPORT/f'baseline-{source}{i}.png')==pair[source]
    preview=json.loads((REPORT/'model.json').read_bytes())
    mesh=sha(HERE/'field/HollowCairnField.mesh')
    assert list(preview['monsters'].values()).count(mesh)==3
    assert baseline['prototype']==preview['prototype']
    panel=(REPORT/'drag.log').read_text('utf8')
    assert 'ISOLATED_COMPLETE DRAG' in panel and 'PANEL_ERROR' not in panel
    assert 'DESK clamp right=6.00 bottom=6.00' in panel
    assert 'hero=0.00 focus=0.00 zoom=0 wood=8 structures=0' in panel
    for i in (1,4):assert f'DESK frame={i} open=false tech=true' in panel
    for i in (2,3,5):assert f'DESK frame={i} open=true tech=true' in panel
    assert 'DESK frame=5 open=true tech=true page=camera' in panel
    g=(REPORT/'model.log').read_text('utf8')
    assert 'GRID right clean wood=7' in g and 'GRID escape clean' in g and 'CANCEL first=true tech=true' in g
    assert 'x=25 y=125 mask=RRRGGGGGG reason=重叠' in g
    poses={name:(actor,*map(float,values)) for name,actor,*values in re.findall(
        r'POSE (\w+) id=(\d+) x=([-\d.]+) y=([-\d.]+) yaw=([-\d.]+) scale=([\d.]+) radius=([\d.]+) model=(\d+)',g)}
    assert poses['preview1'][1:]==(-75,125,90,1.5,0,134293114)
    assert poses['preview2'][1:]==(-75,125,0,1.5,0,134293114)
    assert poses['built'][1:]==(-75,125,0,1.5,75,134293101)
    assert poses['preview1'][0]==poses['preview2'][0]!=poses['built'][0]
    assert poses['preview4'][1:]==(25,125,90,1.5,0,134293115)
    assert poses['preview5'][1:]==poses['preview6'][1:]==(75,125,90,1.5,0,134293114)
    assert poses['preview4'][0]==poses['preview5'][0]!=poses['preview6'][0]
    # Inspect the actual model footprint, independently of Lua's reason flag.
    from PIL import Image
    import numpy as np
    for source in 'ew':
        # Check the title bar itself in both streams. The former location must
        # clear after a move and both locations must clear after F8 hides it.
        for i in range(1,6):
            with Image.open(REPORT/f'drag-{source}{i}.png') as image:
                pixels=np.asarray(image.convert('RGB'),dtype=int)
            for x,y,visible in [(370,141,i==2),(910,176,i in (3,5))]:
                area=pixels[y:y+54,x:x+385]
                ink=(abs(area-[30,52,48]).max(axis=2)<5).mean()
                assert (ink>.75 if visible else ink<.35),(source,i,x,ink)
        for i,cx in enumerate((1280,1280,1280,1334,1362,1362),1):
            with Image.open(REPORT/f'model-{source}{i}.png') as image:
                r,gc,b=np.asarray(image.crop((cx-48,666,cx+48,772)).convert('RGB'),dtype=int).transpose(2,0,1)
            green=((gc-r>38)&(gc-b>15)).sum()
            red=((r-gc>38)&(r-b>25)).sum()
            assert (red>5000 and green<500 if i==4 else green+red<500 if i==3 else green>5000 and red<500),(i,green,red)
    for scene in ('grid','model'):
        g=(REPORT/(scene+'.log')).read_text('utf8')
        rows=re.findall(r'SCALE name=(\w+) n=(\d+) min=(\S+) max=(\S+) variance=(\S+) writes=(\d+) radius=([\d.]+)\.\.([\d.]+)',g)
        names={r[0] for r in rows}
        assert {'ghost','base','form1','form2','form3','fin','boss','hero'}<=names
        assert sum(s.startswith(('wood','ore')) for s in names)==24 and sum(s.startswith('wild') for s in names)==15
        assert len(rows)==len(names)==47
        for name,n,lo,hi,var,w,a,b in rows:
            # Two roaming fins can be killed during the longer photography route.
            # Retain the full 9803 sample window in the separate original replay.
            minimum=30 if name=='ghost' else 210
            if scene=='model' and name.startswith('wild'): minimum=60
            assert int(n)>=minimum and lo==hi and float(var)==0 and w=='1' and a==b,name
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
    assert 'CANCEL first=false tech=false' in b and 'mask=RRRGGGGGG reason=重叠' in b
    assert b.count('radius=0.0 model=134293101')==5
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
    plan=dict(intent=dict(id='Native-9804',kind='construct',role='基础构筑、三向升阶与预览虚影',
                          signal='可建显示绿色建筑，冲突时全模型转红',tags=['solid'],criteria={'radius_delta_max':.1}),
              tracks=dict(form={'footprint_radius':75},behavior={'collision_radius':radius},
                          feedback={'signal':'model-e4.png'}),
              native_review=dict(
                  goal=dict(observable='虚影与成品同网格、朝向及位置，冲突整体变色，零碰撞',counterexample='遮住模型的色块、旋转错位、虚影占格、Esc 未回收'),
                  evidence=dict(prototype='520025 collision_radius_2=0.70/0.445，520033 聚集核 0.70/0.565，520026 首领，520021 原位换模，520034 预览零碰撞',sdk='gameapi7.lua build pointer，unit.lua replace_model / set_transparent_when_invisible',
                                engine='api_get_unit_collision_radius / api_replace_model',runtime=f'{radius} cm，九格，虚影半径零'),
                  authority=dict(owner='wall.place 复核提交，materials 只记一次预扣与提交',duplicates='虚影不写占格，不进建筑、资源和战斗表'),
                  sync=dict(scope='single',clock='Y3 逻辑帧，固定种子 17',sender='单人输入归属，私桌场景内部指令',replay='无多人重连或观战承诺'),
                  cleanup=dict(host='本局 world 与单位',exit='区域、订阅、运动器重开或结算清理',rollback='保留独立 Native-9803'),
                  comparison=dict(scene='种子 17 近营地，2K，原生探针与游戏场景分开执行',
                                  baseline='9803 九格色块遮挡模型，科研界面优先吞掉取消键',native='原生警戒裸样本、Mover 与动态格读回',
                                  hybrid='独立原生零碰撞单位，复用成品几何与朝向，按放置判定切换红绿材质',
                                  decision='hybrid'),
                  proof={k:dict(path=f,sha256=sha(REPORT/f)) for k,f in [('baseline','baseline.log'),('native','native.log'),('hybrid','model.log')]}))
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
