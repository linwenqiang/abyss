"""Collect original captures from the private runner, never from the active desktop."""
from pathlib import Path
import hashlib,json,re,shutil,sys,subprocess
import cv2 as cv, numpy as np
out=Path('../../outputs/V0.18/验真/9801')
def folder(tag):
    return Path(Path(f'private/c{tag}.txt').read_text('utf16').splitlines()[0])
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
    samples=(root/'window.csv').read_text('utf8').splitlines()
    shots=re.findall(r'P0SHOT (\d+) ([\d.]+) (\d+) ([-\d.]+) ([-\d.]+) ([-\d.]+) ([-\d.]+) (\d+)',body)
    assert sorted(int(s[0]) for s in shots)==list(range(1,count+1))
    pairs=[]
    for i in range(1,count+1):
        ordinal=next(j for j,shot in enumerate(shots,1) if shot[0]==str(i))
        sample=next(row.split(',') for row in samples if row.split(',')[1]==str(ordinal))
        assert sample[-2:]==['2560','1440']
        assert digest(root/f'p{int(sample[0]):03d}.png')==digest(root/f'w{i}.png')
        pair={'shot':shots[ordinal-1],'ordinal':ordinal,'window':sample}
        pairs.append(pair)
        for source in 'ew':
            p=root/f'{source}{i}.png'
            image=cv.imdecode(np.fromfile(p,'u1'),cv.IMREAD_COLOR)
            assert image.shape==(1440,2560,3)
            shutil.copyfile(p,out/f'{name}-{p.name}')
            pair[source]=digest(p)
    (out/f'{name}-pairs.json').write_text(json.dumps(pairs,indent=2),'utf8')
    return body



if __name__=='__main__':
    import gate_9801
    for tag,(name,n) in zip(sys.argv[1:],[('native',5),('core',7),('bench',1),('frontier',11)],strict=True):
        collect(tag,name,n)
    gate_9801.create()
    hz,p95=re.search(r'LOAD_END count=30 frames=480 hz=([\d.]+) p95=([\d.]+)',(out/'bench.log').read_text('utf8')).groups()
    (out/'index.html').write_text(Path('9801.html').read_text('utf8').replace('@HZ@',hz).replace('@P95@',p95),'utf8')
    shutil.copyfile('验收9801.md',out/'验收9801.md')
    print('PASS 9801 paired captures and native evidence')
