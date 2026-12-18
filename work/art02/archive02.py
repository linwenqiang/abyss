from pathlib import Path
from PIL import Image
import numpy as np
import re,hashlib,sys,json,shutil,math
root=Path(__file__).resolve().parent
out=root.parents[1]/'outputs/美术/V0.1/Demo-Art-02'
src=Path('E:/y3/games/2.0/game/LocalData/mcp_screenshots')
def sha(f):return hashlib.sha256(f.read_bytes()).hexdigest()
def pack(ver):
    first=ver=='art02'
    folder=out/('首轮' if first else '修正版')
    folder.mkdir(exist_ok=True,parents=True)
    prefix='aby_art02_shelf7_' if first else 'aby_art02_cut9_'
    qa=root.parent/ver/'qa2'
    name='Art02' if first else 'Art02B'
    session=(qa/'session.log').read_text('utf8')
    info=(qa/(name+'.txt')).read_text('utf8',errors='replace')
    items=[s.split('['+name+'] ')[-1] for s in info.splitlines() if '['+name+'] ' in s]
    assert all(k in session for k in ['closed=True','released=True','COMPLETE capture=True','drained=True','workWindowsMax=0'])
    assert items and items[-1]=='ARCHIVE_COMPLETE'
    tags=[s.split()[1] for s in items if s.startswith('SHOT ')]
    errors=[s for s in info.splitlines() if re.search(r'error|stack traceback|exception',s,re.I)]
    print(name,len(tags),'ERRORS',len(errors),errors[:1])
    assert len(tags)==len(set(tags))==(19 if first else 22)
    (folder/'记录.txt').write_text(session+'\n'+'\n'.join(items)+'\n',encoding='utf8')
    files={}
    for t in tags:
        f=src/(prefix+t+'.png')
        save=folder/(t+'.png')
        shutil.copyfile(f,save)
        assert sha(save)==sha(f)
        with Image.open(f) as im:
            assert im.size==(1920,1057)
            im.verify()
        files[f.name]=sha(save)
    print('unique',len(set(files.values())))
    (folder/'SHA256.json').write_text(json.dumps(files,indent=2),encoding='utf8')
    def read(t):
        with Image.open(folder/(t+'.png')) as im:return np.asarray(im.convert('RGB'),np.int16)
    pairs=([('base_night','mass_night'),('mass_night','ridge_night'),('ridge_night','y_night'),('ground','local_night')] if first else [('base_night','cut_night'),('base_day','cut_day'),('wall_night','cut_night'),('cut_night','flat_night'),('cut_night','floor_night'),('cut_night','other_night'),('cut_night','raw_night')])
    audit=[]
    for a,b in pairs:
        m=np.max(np.abs(read(a)-read(b)),axis=2)>12
        m[380:621,860:1051]=False
        yy,xx=np.where(m)
        bounds=[int(x) for x in (xx.min(),yy.min(),xx.max(),yy.max())] if len(xx) else []
        audit.append([a,b,int(m.sum()),bounds])
    print(audit)
    (folder/'差异计数.json').write_text(json.dumps(audit,indent=2),encoding='utf8')
if __name__=='__main__': pack(sys.argv[1])
