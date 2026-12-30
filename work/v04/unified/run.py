"""Collect only signed scene manifests and fresh inactive desktop runs."""
import os,sys,re,subprocess,json,shutil,hashlib
from pathlib import Path
here=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(here))
os.chdir(here)
from gate_9804 import verify_run,inputs,sha
from fusion_assets import report
os.environ.update(PYTHONUTF8='1',ABYSS_TEST_SILENT='1')
read=lambda f:json.loads(f.read_bytes())
def gate(folder):
    checks=read(folder/'offline/checks.json')
    assert len(checks)==23 and not any(checks.values())
    if folder==report:assert read(folder/'offline/inputs.json')==inputs()
def timing(log):
    line,=re.findall('LOAD_END count=30 frames=480 .*',log)
    return list(map(float,re.search(r'hz=([\d.]+) p95=([\d.]+)',line).groups()))
def passed(log):
    hz,p95=timing(log)
    return hz>=29.8 and p95<=50
def archive(folder,name,tag,base,dest):
    assert not (folder/f'{name}.json').exists()
    proof=read(base/'private'/f'{tag}.json')
    assert proof==read(dest/'proof.json')
    scene='bench' if name.startswith('bench') else name
    assert proof['scene']==scene+'_scene.lua' and proof['scene_sha256']==sha(here/proof['scene'])
    assert proof['frame_sha256']==sha(here/'private_frame.lua')
    assert proof['source']=={p.name:sha(p) for p in (base/'src').glob('*.lua')}
    assert proof['release']==('10001' if base==here else '9901')
    for file,title in [('proof.json','.json'),('90.session','.session'),('window.csv','-window.csv'),('AbyssV02_90/maps/EntryMap/script/.log/lua_player01_test_account1.log','.log')]:
        shutil.copyfile(dest/file,folder/(name+title))
    count={'fusion':29,'grid':5,'bench':1}[scene]
    for i in range(1,count+1):
        for s in 'ew':shutil.copyfile(dest/f'{s}{i}.png',folder/f'{name}-{s}{i}.png')
    verify_run(folder,name,count)
    (folder/f'{name}.txt').write_text(dest.name)
    log=(folder/f'{name}.log').read_text('utf8')
    if scene=='bench':
        line,=re.findall('LOAD_END count=30 frames=480 .*',log)
        print(name,line,flush=True)
        return passed(log)
    if scene=='grid':
        rows=re.findall(r'SCALE name=(\w+) n=(\d+) min=(\S+) max=(\S+) variance=(\S+) writes=(\d+) radius=([\d.]+)\.\.([\d.]+)',log)
        assert len({r[0] for r in rows})==len(rows)==47
        assert all(a==b and float(var)==0 and w=='1' and r==s and int(n)>=(30 if label=='ghost' else 210) for label,n,a,b,var,w,r,s in rows)
    if scene=='fusion' and base==here:
        rows=re.findall(r'FUSION_NODE shot=(\d+) zone=(\d).*?model=(\d+) left=(\d+)',log)
        assert [int(r[2]) for r in rows]==[134293102,134293116,134293119,134293117,134293120,134293118]+[134293121]*6+[134293102,134293119,134293120],rows
        assert max(map(int,re.findall(r'clouds=(\d+)',log)))<=4
        assert len(re.findall(r'LIGHT \d x=.*shadow=false',log))==3
    print('PASS',name,dest,flush=True)
    return True
def capture(folder,name,tag):
    gate(report)
    raw=here/'private'
    before=set(raw.glob('p0_*'))
    subprocess.run([sys.executable,'-B','capture_9804.py',tag],check=True)
    dest,=set(raw.glob('p0_*'))-before
    return archive(folder,name,tag,here,dest)
def control():
    base=here.parent/'unifiedcontrol'
    folder=report/'control'
    gate(folder)
    for name,tag in [('fusion','1000100'),('bench','1000101')]:
        dest,=[p.parent for p in (base/'private').glob('p0_*/proof.json') if read(p)==read(base/'private'/f'{tag}.json')]
        archive(folder,name,tag,base,dest)
if __name__=='__main__':
    for cmd in sys.argv[1:]:
        if cmd=='control':control();continue
        name,tag,revision=cmd.split(':')
        folder=report/revision
        folder.mkdir(exist_ok=True)
        if name=='series':
            for j in range(1,4):
                if not capture(folder,'bench'+str(j),tag):
                    print('OUT OF SPEC',revision,j,flush=True)
                    sys.exit(2)
            (folder/'series.json').write_text(json.dumps([(folder/f'bench{i}.txt').read_text() for i in (1,2,3)]))
        elif not capture(folder,name,tag):sys.exit(2)
