"""Build directly from the clean 02 candidate, never from a played directory."""
from pathlib import Path
import json,shutil,sys,subprocess,zipfile,hashlib,time
w=Path(__file__).resolve().parent
out=w.parents[1]/'outputs'
base=w.parent/'demo02/Abyss02'
p=w/'Abyss0322'
src=w/'src'
sc=p/'maps/EntryMap/script'
lib=Path.home()/'Documents/deepseek-harness/default-workspace/y3-research/y3-helper/src/tools/gmpGenerate.ts'
if not p.exists():
 shutil.copytree(base,p)
 ph=json.loads((p/'header.project').read_bytes())
 ph.update(project_id=211563490203674704987853668231905188178,project_name='AbyssDemo0322')
 (p/'header.project').write_text(json.dumps(ph,ensure_ascii=False,indent=4),encoding='utf8')
if '--base' in sys.argv: sys.exit(0)
from generate import questions,main
from assets import import_all,pack_ui
questions()
main()
images=import_all()
for f in src.glob('*.lua'):shutil.copyfile(f,sc/f.name)
subprocess.run(['node',w/'pack.cjs',lib,p.name],check=True)
pack_ui(images)
if '--stage' in sys.argv:sys.exit(0)
subprocess.run([sys.executable,'-B',w/'audit/check.py',p],check=True)
if not (w/'first_build').exists(): (w/'first_build').write_text(str(int(time.time())))
if '--release' not in sys.argv:sys.exit(0)
folder='Y3-Abyss-Demo0322'
staging=w/'release'/folder
shutil.copytree(p,staging/p.name,dirs_exist_ok=True)
(staging/'Play.cmd').write_bytes((out/'Y3-Abyss-Demo02/Play.cmd').read_bytes().replace(b'Abyss02',b'Abyss0322'))
(staging/'先看这里.txt').write_text((w/'play.txt').read_text(encoding='utf-8-sig'),encoding='utf-8-sig')
zpath=w/(folder+'.zip')
with zipfile.ZipFile(zpath,'w',zipfile.ZIP_DEFLATED,compresslevel=4) as z:
 for f in sorted(staging.rglob('*')):
  if f.is_file() or not any(f.iterdir()): z.write(f,f.relative_to(staging.parent).as_posix())
with zipfile.ZipFile(zpath) as z:
 assert z.testzip() is None
 z.extractall(w/'unzip')
dst=w/'unzip'/folder
assert not list(dst.rglob('abyss_camera*.json'))
def inventory(root):
 return {f.relative_to(root):hashlib.sha256(f.read_bytes()).hexdigest() for f in root.rglob('*') if f.is_file()}
assert inventory(dst)==inventory(staging)
log=subprocess.run([sys.executable,'-B','-X','utf8',w/'audit/run.py',dst/p.name],capture_output=True)
(w/'release-check.txt').write_bytes(log.stdout+log.stderr)
print((log.stdout+log.stderr).decode('utf8','replace')[-700:])
log.check_returncode()
target=out/folder
if target.exists():
 assert not list(target.rglob('abyss_camera*.json')), 'keep player settings'
 assert not list(target.rglob('abyss_checklist*')) and not list(target.rglob('*.log')), 'keep player logs'
shutil.copytree(dst,target,dirs_exist_ok=True)
assert inventory(target)==inventory(staging)
shutil.copyfile(zpath,out/zpath.name)
print('Verified',len(inventory(target)),hashlib.sha256(zpath.read_bytes()).hexdigest())
