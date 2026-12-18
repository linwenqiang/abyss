"""python -B 管理/工程复验.py，隔离验证，无需启动游戏。"""
import hashlib, shutil, sys, subprocess, tempfile, zipfile
from pathlib import Path
sys.stdout.reconfigure(encoding='utf-8')
root=Path(__file__).resolve().parents[1]
def snapshot(z):
    return {k:hashlib.sha256(z.read(k)).digest() for k in z.namelist() if not k.endswith('/')}
for archive in sorted((root/'outputs').glob('*.zip')):
    with zipfile.ZipFile(archive) as z:
        assert z.testzip() is None and len(set(z.namelist()))==len(z.namelist())
        print('CRC OK',archive.name,flush=True)
with tempfile.TemporaryDirectory(dir=root/'管理',prefix='工程复验-') as d:
    base=Path(d)
    for item in ['handoff.py','handoffs/queue.json','v011/src','v011/report/read_feedback.py','demo0322/audit','duel/review/probe.lua','v012/src','v012/build.py','v012/qa','v012/pack.cjs','v012/questions.py','v012/play.txt']:
        s=root/'work'/item
        t=base/'work'/item
        t.parent.mkdir(parents=True,exist_ok=True)
        if s.is_dir():
            shutil.copytree(s,t,ignore=shutil.ignore_patterns('__pycache__','*.log','*.txt','first','.git'))
        else:
            shutil.copy2(s,t)
    with zipfile.ZipFile(root/'outputs/Y3-Abyss-Demo0331.zip') as z:
        z.extractall(base/'work/v011/unzip')
        assert all(hashlib.sha256((base/'work/v011/unzip'/k).read_bytes()).digest()==v for k,v in snapshot(z).items())
    print('Restore OK 0331',flush=True)
    # The existing console scenario expects the accepted camera profile outside the public package.
    profile=Path('outputs/Y3-Abyss-Demo0331/Abyss0331/maps/EntryMap/script')
    (base/profile).mkdir(parents=True)
    for name in ('abyss_camera_1.json','abyss_camera_2.json'):
        shutil.copy2(root/profile/name,base/profile/name)
    w=base/'work/v012'
    subprocess.run([sys.executable,'-B',w/'build.py'],cwd=base,check=True)
    out='Y3-Abyss-Demo0332.zip'
    with zipfile.ZipFile(root/'outputs'/out) as a,zipfile.ZipFile(w/out) as b:
        assert snapshot(a)==snapshot(b)
        print('Rebuild OK 0332',len(snapshot(a)),'files',flush=True)
    subprocess.run([sys.executable,'-B',w/'qa/run.py'],cwd=base,check=True)
