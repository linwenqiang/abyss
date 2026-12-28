"""Collect original captures from the private runner, never from the active desktop."""
from pathlib import Path
import hashlib,json,re,shutil,sys,subprocess
from motion_9702 import cv,np,folder,out,movie,scan,encode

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
            if name=='pan' and i>=3:
                hsv=cv.cvtColor(image,cv.COLOR_BGR2HSV)
                mask=cv.inRange(hsv,(29,60,20),(75,255,210))
                mask[:270,:220]=0
                mask[1020:,:]=0
                grass=cv.morphologyEx(mask,cv.MORPH_OPEN,np.ones((12,12),'u1'))
                print('edge',source,i,np.count_nonzero(grass))
                assert np.count_nonzero(grass)<1000
            shutil.copyfile(p,out/f'{name}-{p.name}')
    return body

def media(pan,air):
    scan(9721,'before')
    scan(pan,'after')
    for tag,n in [(9721,'old'),(pan,'new')]:
        shots,t=movie(tag)
        k=19 if n=='old' else int(np.argmin(np.abs(t-580)))
        for j,label in [(k-1,'a'),(k,'b')]:
            cv.imencode('.jpg',shots[j],[cv.IMWRITE_JPEG_QUALITY,96])[1].tofile(out/f'{n}-{label}.jpg')
    for tag,n in [(pan,'pan'),(air,'air')]:
        encode(tag,n)
        data=json.loads(subprocess.check_output(['ffprobe','-loglevel','error','-show_streams','-of','json',out/(n+'.mp4')]))
        stream,=data['streams']
        assert (stream['width'],stream['height'],int(stream['nb_frames']),float(stream['duration']))==(2560,1440,300,10)

def page(pan,swing,air,bench):
    p=collect(pan,'pan',10)
    s=collect(swing,'swing',4)
    a=collect(air,'air',5)
    b=collect(bench,'bench',1)
    assert p.count('PATROL group=')==15 and a.count('AIR zone=')==5
    assert 'RESUME drift=0.000' in s and 'FINAL stage=lose marks=42' in s
    hz,p95=re.search(r'LOAD_END count=30 frames=480 hz=([\d.]+) p95=([\d.]+)',b).groups()
    assert 29<=float(hz)<=31
    assert not any(json.loads((out/'offline/checks.json').read_bytes()).values())
    (out/'index.html').write_text(Path('9702.html').read_text('utf8').replace('@HZ@',hz).replace('@P95@',p95),'utf8')
    shutil.copyfile('验收9702.md',out/'验收9702.md')
    print('PASS',hz,p95,out.resolve())

if __name__=='__main__':
    {'page':page,'media':media}[sys.argv[1]](*map(int,sys.argv[2:]))
