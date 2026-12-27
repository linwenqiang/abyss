"""Compare the first window sample following each observed shot log, without nearest-image selection."""
import csv,json,sys,re
from pathlib import Path
from PIL import Image,ImageChops,ImageStat

def require(ok,msg):
    if not ok:raise ValueError(msg)
def read(path):
    with Image.open(path) as im:
        require(im.size==(2560,1440),f'expected 2560x1440, got {im.width}x{im.height}: {path}')
        rgb=im.convert('RGB')
        require(ImageStat.Stat(rgb.convert('L')).stddev[0]>5,f'flat frame {path}')
        return rgb
def check_session(f,m):
    session=(f/'90.session').read_text()
    require(re.fullmatch(r'PRIVATE (\S+) input=(?!\1 )[^\n]+ UI=0xff job=kill-on-close\npid=[1-9]\d* input=internal-scene-only\nscans=[1-9]\d* privateWindows=[1-9]\d* workWindows=0 empty=True closed=True',session.strip()),'isolation')
    require(all(re.fullmatch('[A-F0-9]{64}',m[k]) for k in ('source','build')),'missing build identity')

def verify(f):
    m=json.loads((f/'manifest.json').read_text())
    check_session(f,m)
    engine=(f/'engine.txt').read_text('utf8')
    require('ISOLATED_COMPLETE' in engine,'scene incomplete')
    legacy=m.get('tag')=='p0_1fc4e6546c37' and 'schema' not in m
    if legacy:
        require('width=2560 height=1440' in engine,'legacy size')
    else:
        sizes=re.findall(r'P0SIZE (\d+) (\d+) (\d+)',engine)
        require(sizes==[(str(i),'2560','1440') for i in range(1,5)],'engine size or missing shot')
    rows=[list(map(float,r.split())) for r in (f/'camera.txt').read_text().splitlines()]
    require(len(rows)==4 and len({r[2] for r in rows})==1,'shot count or identity')
    if not legacy:
        require(m.get('schema')==2,'missing model evidence')
        models=re.findall(r'P0MODEL (\d+) (\d+) (\d+)',engine)
        require(models==[(str(i),str(int(rows[0][2])),str(m['model_xy'][0])) for i in range(1,5)],'model mismatch')
    require(rows==[list(map(float,r.split())) for r in re.findall(r'P0SHOT ([^\r\n]+)',engine)],'telemetry mismatch')
    samples={}
    last_n,last_i,last_t=0,0,-1
    for n,i,t,*size in csv.reader((f/'window.csv').read_text().splitlines()):
        n,i,t=int(n),int(i),int(t)
        require(n==last_n+1 and last_i<=i<=4 and t>last_t,'window sequence')
        last_n,last_i,last_t=n,i,t
        require(legacy or size==['2560','1440'],'client size')
        samples.setdefault(i,f'p{n:03}.png')
    results=[]
    for i,(num,time,unit,x,y,cx,cy,d) in enumerate(rows,1):
        close=i==3
        tx,ty=(x,y+(m['offset'] if close else 0)) if 2<=i<=3 else rows[0][5:7]
        require([x,y]==list(map(float,m['model_xy'][1:])) and num==i,'prop mismatch')
        require(max(abs(tx-cx),abs(ty-cy))<=1 and d*100==(m['near'] if close else 4200),f'camera mismatch {i}')
        require(i in samples,f'no window sample after shot {i}')
        engine=f'e{i}.png'
        diff=ImageChops.difference(read(f/engine),read(f/samples[i]))
        mae=sum(ImageStat.Stat(diff).mean)/3
        results.append(dict(shot=i,engine=engine,window=samples[i],mae=round(mae,4),exact=diff.getbbox() is None))
    require(max(r['mae'] for r in results)<10,'examine large RGB differences')
    return results
if __name__=='__main__':print(json.dumps(verify(Path(sys.argv[1])),indent=2))
