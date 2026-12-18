from pathlib import Path
import json, shutil, sys, hashlib, zipfile, re, time
w=Path(__file__).resolve().parent
out=w.parents[1]/'outputs'
sys.path.insert(0,str(w.parent/'demo0322/audit'))
from check import inventory
from shortcut import shortcut
src=w/'unzip/Y3-Abyss-Demo0331'
live=out/src.name
zipname=src.name+'.zip'
digest=hashlib.sha256((w/zipname).read_bytes()).hexdigest()
report=(w/'qa/release-summary.txt').read_text(encoding='utf8')
import re
assert digest in report and re.search(r'TOTAL [1-9]\d* runs, failed 0 \[\]',report)
groups={}
for line in report.splitlines():
    if line.startswith('RESULT\t'):
        _,clock,W,H,case,passed,n=line.split()
        assert passed==n
        groups[clock,W,H]=groups.get((clock,W,H),0)+int(n)
assert len(groups)==12
print('PASS 12 groups',groups)
with zipfile.ZipFile(w/zipname) as z:
    assert z.testzip()==None
    assert {f[len(src.name)+1:]:z.read(f) for f in z.namelist() if not f.endswith('/')}==inventory(src)
old=out/'Y3-Abyss-Demo0330/Abyss0330/maps/EntryMap/script'
sc=live/'Abyss0331/maps/EntryMap/script'
files={}
for i in (1,2):
    f=old/('abyss_camera_%d.json'%i)
    data=f.read_bytes()
    cfg=json.loads(data)
    assert cfg['version']==2 and cfg['seq']==8+i
    assert cfg['settings']==dict(distance=4200,edge=1,speed=i+1,center_ms=0,follow=1)
    files[f.name]=data
if not live.exists():
    shutil.copytree(src,live)
    for k,data in files.items():(sc/k).write_bytes(data)
assert inventory(live)==inventory(src)|{(sc/k).relative_to(live).as_posix():v for k,v in files.items()}
if not (out/zipname).exists():shutil.copyfile(w/zipname,out/zipname)
assert (out/zipname).read_bytes()==(w/zipname).read_bytes()
print('PASS camera seq10 and archive',digest)
assert not list(sc.glob('abyss_checklist*'))
assert (live/'Play.cmd').read_bytes()==(old.parents[3]/'Play.cmd').read_bytes().replace(b'0330',b'0331')
if '--verify' in sys.argv:
    shortcut(live,'03.3.1','开始试玩-自由筑墙.lnk')
    (w/'verified').write_text(str(int(time.time())))

