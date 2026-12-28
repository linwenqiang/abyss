"""Collect original captures from the private runner, never from the active desktop."""
from pathlib import Path
import hashlib,json,re,shutil,sys,subprocess
import cv2 as cv, numpy as np
out=Path('../../outputs/V0.17/验真/9704')
def folder(tag):
    return Path(Path(f'c{tag}.log').read_text('utf16').splitlines()[0])
def digest(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()

def collect(tag,name,count):
    root=folder(tag)
    proof=json.loads((root/'proof.json').read_bytes())
    assert proof['source']=={p.name:digest(p) for p in Path('src').glob('*.lua')}
    assert proof['scene_sha256']==digest(Path(proof['scene']))
    log=root/'AbyssV02_90/maps/EntryMap/script/.log/lua_player01_test_account1.log'
    body=log.read_text('utf8')
    session=(root/'90.session').read_text('utf8')
    assert all(s in session for s in ['input=internal-scene-only','workWindows=0 empty=True closed=True','PCM silent state=played','-nosound','ABYSS_TEST_SILENT=1'])
    assert 'ISOLATED_COMPLETE' in body and 'FRAME_ERROR' not in body and '[error]' not in body and 'AUDIO_OFF' in body
    for p,d in [(log,name+'.log'),(root/'90.session',name+'.session'),(root/'proof.json',name+'.json'),(root/'window.csv',name+'-window.csv')]:
        shutil.copyfile(p,out/d)
    for i in range(1,count+1):
        for source in 'ew':
            p=root/f'{source}{i}.png'
            image=cv.imdecode(np.fromfile(p,'u1'),cv.IMREAD_COLOR)
            assert image.shape==(1440,2560,3)
            shutil.copyfile(p,out/f'{name}-{p.name}')
    return body


def rect(i):
    a=cv.imdecode(np.fromfile(out/f'core-e{i}.png','u1'),1)
    roi=a[1130:1400,40:300]
    mask=cv.inRange(roi,(210,210,210),(255,255,255))
    r,=[tuple(map(int,c)) for c in cv.connectedComponentsWithStats(mask)[2][1:] if c[2]>30 and c[3]>30]
    x,y,w,h,n=r
    box=mask[y:y+h,x:x+w]
    assert n>2*(w+h) and n<w*h*.22
    for edge in (box[:3],box[-3:],box[:,:3].T,box[:,-3:].T):
        assert np.mean(np.any(edge,axis=0))>.94
    return (x+40,y+1130,w,h)

if __name__=='__main__':
    native,core,bench=map(int,sys.argv[1:])
    collect(native,'native',5)
    c=collect(core,'core',7)
    b=collect(bench,'bench',1)
    assert 'CORE END stage=lose marks=42' in c and 'MELEE_MISS' in c
    a,d,f=map(rect,[1,5,7])
    assert d[2:] == f[2:] and f[0]>d[0] and abs(d[2]/a[2]-2700/4200)<.03
    hz,p95=re.search(r'LOAD_END count=30 frames=480 hz=([\d.]+) p95=([\d.]+)',b).groups()
    assert 29<=float(hz)<=31 and not any(json.loads((out/'offline/checks.json').read_bytes()).values())
    import native_gate
    native_gate.create()
    (out/'index.html').write_text(Path('9704.html').read_text('utf8').replace('@HZ@',hz).replace('@P95@',p95),'utf8')
    shutil.copyfile('验收9704.md',out/'验收9704.md')
    print('PASS',a,d,f,hz,p95)
