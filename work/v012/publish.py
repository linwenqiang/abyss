from pathlib import Path
import json, shutil, sys, hashlib, zipfile, re, time
w=Path(__file__).resolve().parent
out=w.parents[1]/'outputs'
sys.path.insert(0,str(w.parent/'demo0322/audit'))
from check import inventory
from shortcut import shortcut
src=w/'unzip/Y3-Abyss-Demo0332'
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
# 核对从首屏到第二局的连续动作，以及现场窗口的两条计时路径。
for suffix in ('','-live'):
    summary=(w/('qa/release'+suffix+'-summary.txt')).read_text(encoding='utf8')
    assert digest in summary and re.search(r'TOTAL [1-9]\d* runs, failed 0 \[\]',summary)
    for clock,width,height in (groups if not suffix else [(m,'2560','1440') for m in ('local','sync')]):
        raw=(w/f'qa/release{suffix}-{clock}-{width}.txt').read_text(encoding='utf8')
        for case in ('first_session','markers','log5','late','hover','continuous','mixed'):
            results=re.findall(fr'^RESULT\s+{clock}\s+{width}\s+{height}\s+{case}\s+(\d+)\s+(\d+)$',raw,re.M)
            assert len(results)==1 and results[0][0]==results[0][1] and int(results[0][1])>0, (case,clock,width)
        assert re.findall(r'^SESSION\t(\S+)\t',raw,re.M)==[
            'entry','adjusted','placed-1','built-1','placed-2','built-2','click-2','released','target-swapped','R','replay']
        assert re.search(r'LOG5.*elapsedMs\s+167\s+oldHP\s+114\s+damage\s+0\b',raw)
print('PASS 14 player journeys and replay of previous target-switch failure')
with zipfile.ZipFile(w/zipname) as z:
    assert z.testzip()==None
    assert {f[len(src.name)+1:]:z.read(f) for f in z.namelist() if not f.endswith('/')}==inventory(src)
old=out/'Y3-Abyss-Demo0331/Abyss0331/maps/EntryMap/script'
sc=live/'Abyss0332/maps/EntryMap/script'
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
assert (live/'Play.cmd').read_bytes()==(old.parents[3]/'Play.cmd').read_bytes().replace(b'0331',b'0332')
if '--verify' in sys.argv:
    shortcut(live,'03.3.2','开始试玩-先建后战.lnk')
    (w/'verified').write_text(str(int(time.time())))

