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
SCENES={'world':16,'interaction':12,'loop':37,'natural':None,'contact':4,'stress':19}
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


def audit(folder,export=None):
    assert __debug__, 'Run without -O'
    assert folder.parent.resolve()==(HERE/'private').resolve() and re.fullmatch('p0_[0-9a-f]{32}',folder.name)
    proof=json.loads((folder/'proof.json').read_bytes())
    scene=proof['scene'].removesuffix('_scene.lua')
    assert scene in SCENES and proof['release']=='9201'
    assert sha(HERE/proof['scene'])==proof['scene_sha256']
    src={f.name:sha(f) for f in (HERE/'src').glob('*.lua')}
    assert src==proof['source']
    mp=folder/'AbyssV02_90/maps/EntryMap'
    assert {f.name:sha(f) for f in (mp/'script').glob('*.lua')}==proof['scripts']
    assert sha(next(mp.glob('*.gmp')))==proof['gmp']
    raw=mp/'script/.log/lua_player01_test_account1.log'
    log=raw.read_text(encoding='utf8')
    assert 'ISOLATED_COMPLETE' in log and 'FORCED_POINT' not in log
    assert not re.search(r'\[\s*error\s*\]|FRAME_ERROR|HUD_ERROR|WALL_ERROR|PANEL_ERROR|LIST_ERROR|MODEL_UNAVAILABLE|stack traceback:',log,re.I)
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
    shots=re.findall(r'P0SHOT (\d+) ([^\r\n]+)',log)
    count=SCENES[scene] or int(re.search(r'ISOLATED_COMPLETE NATURAL win (\d+)',log)[1])
    assert sorted(int(i) for i,_ in shots)==list(range(1,count+1))
    sample={}
    for row in (folder/'window.csv').read_text().splitlines():
        num,index,time,width,height=map(int,row.split(','))
        assert (width,height)==SIZE
        sample.setdefault(index,(num,time))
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
