"""Evidence and timestamped cue matching for a 9602 private capture."""
from pathlib import Path
import numpy as np, soundfile as sf
import json,re,shutil,sys,hashlib
from collections import Counter
here=Path(__file__).resolve().parent
out=here.parents[1]/'outputs/V0.16/验真/9602'
release=out.parents[1]/'Y3-Abyss-V016/Native-9602'
bank=release/'samples'
proof=json.loads((release/'build.json').read_bytes())
for name,source in [('natural',sys.argv[1]),('bench',sys.argv[2])]:
    root=here/'private'/source
    if not root.exists():
        root=here.parents[1]/'outputs/private-evidence'/source
    dest=out/name
    dest.mkdir(exist_ok=True)
    scene=json.loads((root/'proof.json').read_bytes())
    assert scene['source']==proof['source'] and scene['release']=='9602'
    for f in ['90.session','proof.json','window.csv']:
        shutil.copyfile(root/f,dest/f)
    for f in root.glob('e*.png'):shutil.copyfile(f,dest/f.name)
    wav={f.name:hashlib.sha256(f.read_bytes()).hexdigest() for f in (root/'samples').glob('*.wav')}
    assert wav==proof['wav']
    runner=here/'private'/('runner9661' if name=='natural' else 'runner9662')
    source=(runner/'CampMix.cs').read_text('utf8')
    if name=='natural':
        source=re.sub(r'\n            using var raw=.*?while\(!stop && !File.Exists', '            while(!stop && !File.Exists',source,flags=re.S)
        source=source.replace('marks.WriteLine($"{Environment.TickCount64},{Blocks},{key}");','')
        source=re.sub(r'marks.WriteLine.*?if\(silent\) Array.Clear','if(silent) Array.Clear',source,flags=re.S)
    assert source==(release/'CampMix.cs').read_text('utf8')
    (dest/'binding.json').write_text(json.dumps(dict(mix=proof['mix'],wav=wav,source=scene['source'],instrumented=hashlib.sha256((runner/'CampMix.cs').read_bytes()).hexdigest()),indent=2))
    assert 'workWindows=0 empty=True closed=True' in (root/'90.session').read_text()
    shutil.copyfile(root/'AbyssV02_90/maps/EntryMap/script/.log/lua_player01_test_account1.log',dest/'engine.log')
    log=(dest/'engine.log').read_text('utf8')
    if name=='natural':
        assert 'ISOLATED_COMPLETE NATURAL win' in log
        print(re.findall(r'NATURAL_LEDGER .*',log)[0])
    else:
        print(re.findall(r'LOAD_END count=30 frames=480 .*',log)[0])
a,r=sf.read(out/'session.wav')
assert r==24000
events=[(int(b),k) for _,b,k in (row.split(',') for row in (out/'marks.csv').read_text().splitlines()) if k!='pcm']
print(Counter(k for b,k in events))
starts=[0]+[b for b,k in events if k=='wave']+[next(b for b,k in events if k=='win')]
for i,(l,h) in enumerate(zip(starts,starts[1:])):
    eventsHere=[b for b,k in events if l<=b<h and k!='cancel']
    print(i,'start',l/50,'count',len(eventsHere),'perSec',round(50*len(eventsHere)/(h-l),2),'peak/sec',max(sum(t<=b<t+50 for b in eventsHere) for t in eventsHere))
def match(x,y):return float(np.dot(x,y)/(np.linalg.norm(x)*np.linalg.norm(y)+1e-12))
for b,k in events:
    if k not in ['line','warning','fan','fuse','cut']:continue
    y=sf.read(bank/(k+'.wav'))[0][:19200:2]
    i=b*480
    hit=match(a[i:i+len(y)],y)
    blank=match(a[i-len(y):i],y)
    print(k,b/50,'matched/preceding',round(hit,3),round(blank,3))
    assert hit>blank+.12
assert len([b for b,k in events if k in ['line','fan','warning']])==4
print('PASS')

