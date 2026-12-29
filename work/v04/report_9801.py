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
    for i in range(1,count+1):
        for source in 'ew':
            p=root/f'{source}{i}.png'
            image=cv.imdecode(np.fromfile(p,'u1'),cv.IMREAD_COLOR)
            assert image.shape==(1440,2560,3)
            shutil.copyfile(p,out/f'{name}-{p.name}')
    return body



if __name__=='__main__':
    import gate_9801
    for tag,(name,n) in zip(sys.argv[1:],[('native',5),('core',7),('bench',1),('frontier',11)],strict=True):
        collect(tag,name,n)
    gate_9801.create()
    shutil.copyfile('9801.html',out/'index.html')
    print('PASS 9801 paired captures and native evidence')
