"""Collect original captures from the private runner, never from the active desktop."""
from pathlib import Path
import hashlib,json,re,shutil,sys,subprocess
import cv2 as cv, numpy as np
out=Path('../../outputs/V0.18/验真/9802')
def folder(tag):
    return Path(Path(f'private/c{tag}.txt').read_text('utf16').splitlines()[0])
def digest(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()

def collect(tag,name,count):
    root=folder(tag)
    proof=json.loads((root/'proof.json').read_bytes())
    if name=='baseline':
        old=json.loads((out.parents[1]/'Y3-Abyss-V018/Native-9801/build.json').read_bytes())
        assert proof['source']==old['source'] and proof['release']=='9801'
    else:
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
    import gate_9802
    mid=folder(sys.argv[1])
    handoff=mid/'AbyssV02_90/maps/EntryMap/script/.log/lua_player01_test_account1.log'
    assert 'distance=475.29' in handoff.read_text('utf8')
    assert 'workWindows=0 empty=True closed=True' in (mid/'90.session').read_text('utf8')
    for src,ext in [(handoff,'log'),(mid/'90.session','session'),(mid/'proof.json','json')]:
        shutil.copyfile(src,out/('handoff-before.'+ext))
    for tag,(name,n) in zip(sys.argv[2:],[('baseline',3),('aggro',3),('relock',4),('native',5),('core',7),('bench',1),('frontier',11)],strict=True):
        collect(tag,name,n)
    gate_9802.create()
    hz,p95=re.search(r'LOAD_END count=30 frames=480 hz=([\d.]+) p95=([\d.]+)',(out/'bench.log').read_text('utf8')).groups()
    ag=(out/'aggro.log').read_text('utf8')
    struck=float(re.search(r'HIT round=1 t=([\d.]+)',ag)[1])
    chase=float(re.search(r'MARCH t=([\d.]+).*?goal=hero',ag)[1])
    distance,last=re.search(r'displacement=([\d.]+) last=([\d.]+)',ag).groups()
    edge=(out/'relock.log').read_text('utf8')
    contact=re.search(r'RELOCK contact gap=([\d.]+)',edge)[1]
    values={'HZ':hz,'P95':p95,'LAG':f'{chase-struck:.3f}','DIST':distance,'LAST':last,
            'CONTACT':f'首领在 9.800 秒开始近战起手，9.900 秒时距开拓者 {contact} 厘米。'}
    for file,dest in [('9802.html','index.html'),('验收9802.md','验收9802.md')]:
        content=Path(file).read_text('utf8')
        for key,val in values.items():
            content=content.replace('@'+key+'@',val)
        assert not re.search(r'@[A-Z0-9]+@',content)
        (out/dest).write_text(content,'utf8')
    print('PASS 9802 paired captures and native evidence',values)
