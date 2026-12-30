"""Check the private desktop proof, the first window sample for every request and the actual Lua log."""
from pathlib import Path
import csv
import hashlib
import json
import re
import shutil
import statistics
from PIL import Image, ImageChops, ImageStat

HERE=Path(__file__).resolve().parent
from scene_manifest import SCENES
SIZE=(2560,1440)


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def fields(log,marker):
    return [dict(re.findall(r'(\w+)=([^ ]+)',s.split(marker,1)[1]))
            for s in log.splitlines() if marker in s]


def stress_metrics(folder,log):
    rounds=fields(log,'STRESS_TIMING ')
    resets=fields(log,'STRESS_CLEAN ')
    views=fields(log,'STRESS_VIEW ')
    cpu=fields(log,'STRESS_CPU ')
    assert len(rounds)==len(resets)==9 and len(views)==18
    with (folder/'memory.csv').open('r',encoding='ascii') as f:
        memory=list(csv.DictReader(f))
    for i,(row,reset) in enumerate(zip(rounds,resets),1):
        n=min(30,15+i*5)
        assert int(row['cycle'])==int(reset['cycle'])==i and int(row['count'])==n
        assert float(row['configured'])==30 and int(row['frames'])>=209
        assert abs(float(row['game'])*30-int(row['frames']))<1.01
        assert abs(float(row['hz'])-int(row['frames'])/float(row['real']))<.01
        assert int(row['bolts'])>=3 and int(row['ui'])>0
        assert (reset['actors'],reset['map'],reset['trees'])==('0','20','14')
        for view in views[(i-1)*2:i*2]:
            assert int(view['cycle'])==i and int(view['live'])==int(view['onScreen'])==n
            assert view['models']=='4' and view['slots']=='6' and int(view['slows'])>0
            assert view['event']=='surge:active'
        clean=[m for m in memory if int(m['loads'])==int(m['cleans'])==i]
        assert clean,('missing native memory sample',i)
        reset['privateMiB']=round(statistics.median(int(m['privateBytes']) for m in clean)/2**20,2)
        reset['handles']=int(statistics.median(int(m['handles']) for m in clean))
    steady=rounds[2:]
    clean=resets[2:]
    hz=[float(m['hz']) for m in steady]
    heap=[float(m['heapKB']) for m in clean]
    native=[float(m['privateMiB']) for m in clean]
    handle=[m['handles'] for m in clean]
    pools=[int(m['fxPool']) for m in clean]
    measured=dict(meanHz=round(sum(int(m['frames']) for m in steady)/sum(float(m['real']) for m in steady),3),
                  minHz=min(hz),maxHz=max(hz),worstP95ms=max(float(m['p95']) for m in steady),
                  worstP99ms=max(float(m['p99']) for m in steady),maxGapMs=max(float(m['max']) for m in steady),
                  minHeapKB=min(heap),maxHeapKB=max(heap),minPool=min(pools),maxPool=max(pools),
                  privateMiB=native,handles=handle,
                  nativeMedianDeltaMiB=round(statistics.median(native[-3:])-statistics.median(native[:3]),2),
                  heapDeltaKB=round(heap[-1]-heap[0],2))
    return dict(summary=measured,timing=rounds,resets=resets,views=views,cpu=cpu)


def check_stress(data):
    # 测实际经过时间，后台窗口渲染帧率不在此断言内。重复满载后的引擎缓存按三轮中位数比较。
    s=data['summary']
    assert s['meanHz']>=29 and s['minHz']>=28 and s['worstP95ms']<=1000/15,s
    assert s['maxHeapKB']-s['minHeapKB']<256 and s['maxPool']-s['minPool']<=16,s
    assert s['nativeMedianDeltaMiB']<64 and s['handles'][-1]-s['handles'][0]<32,s


def scene_shots(log):
    active=None
    shots=[]
    for line in log.splitlines():
        ready=re.search(r'READY round=\d+ hero=(\d+)',line)
        if ready: active=ready[1]
        match=re.search(r'P0SHOT (\d+) (.+)',line)
        if match:
            shot,data=match.groups()
            assert active and data.split()[1]==active,('wrong hero',active,line)
            shots.append((shot,data))
    assert len(shots)==log.count('P0SHOT '),'incomplete screenshot log'
    return shots


def check_telemetry(scene,shots,count):
    assert sorted(int(i) for i,_ in shots)==list(range(1,count+1))
    last=0
    east=None
    for i,detail in shots:
        n=int(i)
        t,actor,hx,hy,cx,cy,zoom=detail.split()
        assert float(t)>last and int(actor)>0,(i,detail)
        last=float(t)
        hx,hy,cx,cy=map(float,(hx,hy,cx,cy))
        assert all(abs(v)<=3500 for v in (hx,hy,cx,cy))
        # Y3 的整数接口截尾，例如 3299.9 cm 可以读成 32，缩放另用投影跨度验真。
        distance=33 if scene=='interaction' and n in (10,11) else 42
        x,y=-260,105
        if scene=='world' and n in (4,5,6): x,y=-340,705
        if (scene=='world' and n==16) or (scene=='lifecycle' and n==6): x=-2490
        if scene=='lifecycle' and n==7: distance=33
        if scene=='stress' and n<19: x=45
        if scene=='loop' and n in (11,12):
            # 29 秒处向东推边 0.21 秒，必须到达相同落点。容差覆盖一次逻辑帧的起停量化。
            if n==11:
                assert abs(cx-616.5)<150,(n,cx)
                east=cx
            assert east is not None
            x=east
        if scene=='traverse' and n<=4:
            assert 300<cy<3450,(n,cy)
            y=cy
        if scene=='traverse' and n>4:
            x,y=[(-580,315),(45,355),(1575,-300),(2125,325)][n-5]
        if scene=='interaction' and n==10: x,y=-1175,175
        if scene=='interaction' and n==11: x,y=hx,hy
        assert int(zoom) in (distance-1,distance) and abs(cx-x)<1 and abs(cy-y)<1,(scene,i,detail)


def first_samples(rows,count):
    sample={}
    ordinal,stamp=0,-1
    for expected,row in enumerate(rows,1):
        num,index,time,width,height=map(int,row.split(','))
        assert (width,height)==SIZE and num==expected and time>stamp,row
        assert ordinal<=index<=min(ordinal+1,count),row
        ordinal,stamp=index,time
        sample.setdefault(index,(num,time))
    assert ordinal==count,(ordinal,count)
    return sample


def check_scene(proof,log):
    assert log.count('LIVING tick=60')==1
    assert all(log.count('GROTTO model='+str(i))==1 for i in range(134293113,134293128))
    assert log.count('SCENERY cells=2821')==1
    assert log.count('GROTTO model=134293109')==2 and log.count('GROTTO model=134293110')==6
    assert all(log.count('GROTTO model='+str(i))==1 for i in [134293111,134293112])
    if proof['scene']=='traverse_scene.lua':
        assert log.count('SOUTH case=')==4 and log.count('OBSTACLE case=')==4
        assert 'ISOLATED_COMPLETE TRAVERSE' in log
        for case in range(1,5):
            pan=[float(v) for v in re.findall(rf'PAN case={case} sample=\d+ y=(-?[\d.]+)',log)]
            assert len(pan)==15 and all(b>a for a,b in zip(pan,pan[1:])) and pan[-1]-pan[0]>500,pan
            near,side,travel=map(float,re.search(rf'OBSTACLE case={case} near=([\d.]+) side=([\d.]+) travel=([\d.]+)',log).groups())
            assert near>=40 and side>=40 and travel>=(500 if case<4 else 200),(case,near,side,travel)
        assert 'PROBE case=1 x=0.5000 y=0.0080 hud=true' in log
    elif proof['scene']=='natural_scene.lua':
        assert 'ISOLATED_COMPLETE NATURAL win' in log and '[error]' not in log and 'FORCED_POINT' not in log
        assert log.count('READY round=')==1 and 'READY round=1' in log and 'wood=8 wave=1 prep=24' in log
        rows=re.findall(r'NATURAL tag=phase t=([\d.]+) stage=(\w+) wave=(\d+)',log)
        assert [(s,int(w)) for _,s,w in rows]==[('prep',1),('fight',1),('rest',2),('fight',2),('rest',3),
                                                ('fight',3),('rest',4),('fight',4),('win',4)],rows
        assert 23.9<=float(rows[1][0])<=24.4
        assert all(9.7<=float(rows[i+1][0])-float(rows[i][0])<=10.4 for i in (2,4,6)),rows
        for marker in ('tag=equip-farm-G','tag=equip-wood-G','farms=2 double=1','[Grove] DOUBLE +2',
                       '成功拦截 · 链弧已入包','ore result','surge active','RALLY count=4','result=win wave=4',
                       *(f'tag=unlock{i}-gun' for i in range(3,7))):
            assert marker in log,marker
        ore,auto,hand,cost,slots,left=map(int,re.search(
            r'NATURAL_LEDGER opening=8 ore=(\d+) auto=(\d+) hand=(\d+) construction=(\d+) expansion=(\d+) balance=(\d+)',log).groups())
        assert ore>0 and ore%2==0 and auto>0 and slots==68 and 8+ore+auto+hand-cost-slots==left
    elif proof['scene']=='living_scene.lua':
        assert 'ISOLATED_COMPLETE LIVING' in log and 'LIVING_BEGIN distance=4200' in log and 'LIVING_END' in log
        assert '[Grove] AUTO +1' in log
    elif proof['scene']=='stress_scene.lua':
        assert 'ISOLATED_COMPLETE STRESS 9' in log and '[error]' not in log
        assert log.count('STRESS_TIMING cycle=')==log.count('STRESS_CLEAN cycle=')==9
        assert log.count('STRESS_VIEW cycle=')==18 and 'FORCED_POINT' not in log
        assert log.count('WATCH_POINT actor=')==20+25+30*7
        for marker in ('[Construct] ARC hop=2','[Construct] PULSE','HEAL id=','surge active'):
            assert marker in log,marker
    else:
        assert 'ISOLATED_COMPLETE F8' in log
    if proof['scene']=='contact_scene.lua':
        assert 'FORCED_POINT' not in log and '[error]' not in log
        checks=[r.split('CONTACT_TEST ')[1] for r in log.splitlines() if 'CONTACT_TEST ' in r]
        assert len(checks)==4 and all('ok=true' in r for r in checks),checks
        assert log.count('WATCH_POINT actor=')==13
        sync=fields(log,'SYNC_IMPACT ')
        assert [r['weak'] for r in sync]==['1','2']
        assert all(float(r['delta'])==0 and r['hero']=='298' and r['counters']=='2'
                   and r['survivor']=='58' and r['victim']=='false' for r in sync),sync
        motion=fields(log,'MOTION ')
        impacts=fields(log,'HERO_IMPACT ')
        assert len(impacts)==len(motion)==5 and log.count('MELEE_TEST i=')==5
        for i,(kind,frame,damage) in enumerate((('fin',11,11),('ram',15,19),('bell',18,13),
                                                ('boss',25,28),('bell',18,0)),1):
            start,row=motion[i-1],impacts[i-1]
            assert start['kind']==row['kind']==kind and int(start['i'])==int(row['i'])==i
            assert start['due']==row['due'] and abs(float(start['due'])-float(start['began'])-frame/24)<.002
            assert int(row['frames'])>=4 and row['early']=='false' and -.0001<=float(row['delta'])<=.067,row
            assert int(row['counters'])==int(i<5) and abs(float(row['damage'])-damage)<.01,row
            assert (float(row['moved'])<.01 if i<5 else float(row['moved'])>200),row
        assert float(impacts[-1]['gap'])>589.6
        peaks=fields(log,'MELEE_PEAK ')
        assert len({(p['source'],p['seq']) for p in peaks})==len(peaks)>=4
        assert all(-.001<=float(p['t'])-float(p['due'])<=.068 and
                   abs(float(p['before'])-float(p['actual'])-float(p['after']))<.02 for p in peaks)
    if proof['scene']=='lifecycle_scene.lua':
        assert [r['id'] for r in fields(log,'F8_EVENT ')]==['ore','raid','surge']
        rows=fields(log,'PETAL_PAID ')
        assert [(int(r['slot']),int(r['cost']),int(r['wood'])) for r in rows]==[
            (3,6,93),(4,12,81),(5,20,61),(6,30,31)]
        assert log.count('SIX_IN keys=567890 order=XFZCGE')==2
        assert [(r['mode'],r['count']) for r in fields(log,'SIX_RETURN ')]==[
            ('demolished','6'),('destroyed','6')]
        assert int(re.search(r'GUIDE end=(\d+)',log)[1])>1
        for marker in ('GUIDE return=对局','F8_DISTANCE current=3300 restart=4200',
                       'ESCAPE edit=cancel panel=fold preview=cancel','ESCAPE edit=cancel panel=fold inventory=cancel',
                       'lethal=true','RAID_CORPSE references=0 poses=1 loot=1','RAID_REAP poses=0 loot=1',
                       'LIFECYCLE_CLEAN actors=0 structures=0 trees=14 marks=20 wood=8'):
            assert marker in log,marker
    if proof['scene']=='interaction_scene.lua':
        widths=re.findall(r'ZOOM_PROBE shot=(\d+) command=(\d+) raw=(\d+) span=([\d.]+) measured=([\d.]+)',log)
        assert [int(n) for n,*_ in widths]==[1,10,11,12],widths
        for n,requested,raw,pixels,measured in widths:
            want=3300 if int(n) in (10,11) else 4200
            assert int(requested)==want and want//100-1<=int(raw)<=want//100
            assert abs(4200*float(widths[0][3])/float(pixels)-want)<12 and abs(float(measured)-want)<12
        for marker in ('MODEL_UNAVAILABLE','MODEL_RETRY','HUD_ERROR','[error]','WALL_ERROR'):
            assert marker not in log,marker
        for marker in ('CENTER round=','WHEEL distance=3300','UNBLOCKED cancel','RECEIPTS repair=69 refund=1','HOVER rich=48'):
            assert marker in log,marker
    if proof['scene']=='world_scene.lua':
        assert '[error]' not in log and 'FORCED_POINT' not in log
        impacts=re.findall(r'IMPACT shape=(\w+) samples=(\d+) drift=([\d.]+) error=([\d.]+) delta=(-?[\d.]+) damage=(\d+)',log)
        assert [i[0] for i in impacts]==['line','fan','circle'] and log.count('SMASH targets=1')==3,impacts
        for shape,samples,drift,error,delta,hp in impacts:
            assert int(samples)>=30 and float(drift)<.01 and float(error)==0 and -.0001<=float(delta)<=.067 and int(hp)==94
        for marker in ('ore active','raid active','surge active','skill=line','skill=fan','skill=circle','BOSS_NOTICE 请先点轮盘解锁该槽',
                       'marks=20 trees=14 gate=5','[Loot] 掠夺 · 链弧 +1','RALLY count=4'):
            assert marker in log,marker
    if proof['scene']=='loop_scene.lua':
        assert '[error]' not in log and log.count('FACING frame=')==32
        assert 'UNLOCK 3' in log and 'UNLOCK 4' in log and 'STATION 采集+链弧+感能 radius=680' in log
        assert '[Loot] 掠夺 · 疾锋 +1' in log and '[Loot] 掠夺 · 棘甲 +1 · 感能 +1' in log
        # 原 49 名角色与额外的一名游荡精英都要逐一受位置写入监视。
        watched=re.findall(r'WATCH_POINT actor=(\d+)',log)
        assert len(watched)==len(set(watched))==50 and log.count('[WorldEvent] raid active')==1
        assert 'FORCED_POINT' not in log and 'SMASH targets=1' in log
        angles=fields(log,'FACING ')
        for model in ('134255819','134249948','134266583','134270756'):
            rows=[a for a in angles if a['model']==model]
            assert [int(a['frame']) for a in rows]==list(range(29,37)),rows
            assert all(a['difference']=='0.000' for a in rows),rows
        assert log.count('RALLY count=4')==2 and 'FOUR_WAVES_COMPLETE' in log and 'result=win wave=4' in log
        assert 'RANGED source=' in log and '[Meme] 反伤' in log
        for marker in ('[Grove] DOUBLE +2','HEAL id=','ARC hop=2','[Loot] 掠夺 · 生机 +1','[Loot] 掠夺 · 链弧 +1'):
            assert marker in log, marker
        assert '[Grove] HAND +2' in log and '[Grove] AUTO +1' in log
        assert '[Construct] FIRE' in log and '自动采集' in log


def audit(folder,export=None):
    assert __debug__, 'Run without -O'
    assert folder.parent.resolve() in ((HERE/'private').resolve(), (HERE.parents[1]/'outputs/private-evidence').resolve()) and re.fullmatch('p0_[0-9a-f]{32}',folder.name)
    proof=json.loads((folder/'proof.json').read_bytes())
    scene=proof['scene'].removesuffix('_scene.lua')
    assert scene in SCENES and proof['release']=='9305'
    assert sha(HERE/proof['scene'])==proof['scene_sha256']
    assert sha(HERE/'private_frame.lua')==proof['frame_sha256']
    src={f.name:sha(f) for f in (HERE/'src').glob('*.lua')}
    assert src==proof['source']
    mp=folder/'AbyssV02_90/maps/EntryMap'
    assert {f.name:sha(f) for f in (mp/'script').glob('*.lua')}==proof['scripts']
    assert sha(next(mp.glob('*.gmp')))==proof['gmp']
    raw=mp/'script/.log/lua_player01_test_account1.log'
    log=raw.read_text(encoding='utf8')
    assert 'ISOLATED_COMPLETE' in log and 'FORCED_POINT' not in log
    assert not re.search(r'\[\s*error\s*\]|FRAME_ERROR|HUD_ERROR|WALL_ERROR|PANEL_ERROR|LIST_ERROR|MODEL_UNAVAILABLE|stack traceback:',log,re.I)
    check_scene(proof,log)
    session=(folder/'90.session').read_text(encoding='utf8')
    assert re.search(r'PRIVATE Abyss30_[0-9a-f]+ input=\S+ UI=0xff job=kill-on-close',session)
    assert re.search(r'pid=[1-9]\d* input=internal-scene-only',session)
    assert re.search(r'scans=[1-9]\d* privateWindows=[1-9]\d* workWindows=0 empty=True closed=True',session)
    results={'scene':scene,'session':folder.name,'commit':proof['commit'],'gmp':proof['gmp'],
             'log_sha256':sha(raw),'pairs':[]}
    if scene=='stress':
        metrics=stress_metrics(folder,log)
        (folder/'metrics.json').write_text(json.dumps(metrics,indent=2),encoding='utf8')
        print('Stress',metrics['summary'])
        check_stress(metrics)
    shots=scene_shots(log)
    count=SCENES[scene] or int(re.search(r'ISOLATED_COMPLETE NATURAL win (\d+)',log)[1])
    check_telemetry(scene,shots,count)
    sample=first_samples((folder/'window.csv').read_text().splitlines(),count)
    files=['proof.json','90.session','window.csv']
    if scene=='stress':
        files+=['memory.csv','metrics.json']
    for order,(i,detail) in enumerate(shots,1):
        n,tick=sample[order]
        engine,win=folder/f'e{i}.png',folder/f'w{i}.png'
        assert sha(win)==sha(folder/f'p{n:03}.png')
        assert f'P0SIZE {i} 2560 1440' in log
        with Image.open(engine) as one,Image.open(win) as two:
            assert one.size==two.size==SIZE and one.format==two.format=='PNG'
            a,b=one.convert('RGB'),two.convert('RGB')
            assert min(max(ImageStat.Stat(img).stddev) for img in (a,b))>8
            mae=sum(ImageStat.Stat(ImageChops.difference(a,b)).mean)/3
            assert mae<10,(scene,i,mae)
        files.extend((engine.name,win.name))
        results['pairs'].append(dict(shot=int(i),order=order,firstSample=n,sampleMs=tick,telemetry=detail,
                                    engine=engine.name,window=win.name,mae=round(mae,4),engine_sha256=sha(engine),window_sha256=sha(win)))
    results['maxMAE']=max(p['mae'] for p in results['pairs'])
    (folder/'pairs.json').write_text(json.dumps(results,indent=2),encoding='utf8')
    if export is not None:
        dest=export/scene
        dest.mkdir(exist_ok=False,parents=True)
        for name in [*files,'pairs.json']:
            shutil.copyfile(folder/name,dest/name)
            assert sha(folder/name)==sha(dest/name)
        shutil.copyfile(raw,dest/'engine.log')
        assert sha(dest/'engine.log')==results['log_sha256']
    print('PASS L3',scene,count,'2K pairs, max RGB MAE',results['maxMAE'])
    return results
