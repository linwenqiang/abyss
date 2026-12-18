"""Build only from the unplayed 0322 release snapshot. Art/data sections are unchanged."""
import sys,hashlib,json,shutil,zipfile,subprocess,time
from pathlib import Path
w=Path(__file__).resolve().parent
out=w.parents[1]/'outputs'
b=w.parent/'demo0322'
sys.path.insert(0,str(b/'audit'))
import check
import questions
folder='Y3-Abyss-Demo0330'
base=b/'unzip/Y3-Abyss-Demo0322'
stage=w/'stage'/folder
p=stage/'Abyss0330'
sc=p/check.SCRIPT
check.ID=211563490203674704987853668231905188330
if not p.exists():
    shutil.copytree(base/'Abyss0322',p)
hdr=json.loads((p/'header.project').read_bytes())
hdr.update(project_id=check.ID,project_name='AbyssDemo0330')
(p/'header.project').write_text(json.dumps(hdr,ensure_ascii=False,indent=4),encoding='utf8')
for f in (w/'src').glob('*.lua'):shutil.copyfile(f,sc/f.name)
assert not list(sc.rglob('abyss_*.*')) and not any(f.is_file() for f in sc.rglob('*.log'))
subprocess.run(['node',w/'pack.cjs',check.LIB,p.relative_to(w)],check=True)
(stage/'Play.cmd').write_bytes((base/'Play.cmd').read_bytes().replace(b'Abyss0322',b'Abyss0330'))
(stage/'先看这里.txt').write_text((w/'play.txt').read_text(encoding='utf8'),encoding='utf-8-sig')
zpath=w/(folder+'.zip')
with zipfile.ZipFile(zpath,'w',zipfile.ZIP_DEFLATED,compresslevel=4) as z:
    for f in sorted(stage.rglob('*')):
        if f.is_file() or not any(f.iterdir()):z.write(f,f.relative_to(stage.parent).as_posix())
dst=w/'unzip'/folder
with zipfile.ZipFile(zpath) as z:
    assert z.testzip() is None
    z.extractall(w/'unzip')
assert check.inventory(dst)==check.inventory(stage)
assert json.loads((p/'header.project').read_bytes()) == json.loads((base/'Abyss0322/header.project').read_bytes())|dict(project_id=check.ID,project_name='AbyssDemo0330')
subprocess.run([sys.executable,'-B',w/'qa/run.py','--static-only','--zip',zpath],check=True)
if not (w/'first_build').exists():(w/'first_build').write_text(str(int(time.time())))
print('PASS zip',hashlib.sha256(zpath.read_bytes()).hexdigest())
