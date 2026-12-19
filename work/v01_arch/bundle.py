"""Build V0.1 isolated baseline work/v01_arch from Demo 03.3.2 clean ZIP.
Never modifies work/v012, work/sboxC3, work/builderGame, or outputs/ legacy packages.
"""
from pathlib import Path
import sys
import shutil
import subprocess
import json
import zipfile

w = Path(__file__).resolve().parent
root = w.parents[1]
out = root / 'outputs'
sys.path.insert(0, str(w.parent / 'demo0322/audit'))
import check

FOLDER = 'Y3-Abyss-V01'
BASE_NAME = 'Y3-Abyss-Demo0332'
BASE_SHA = 'dca29dd7a587c26be6c575c0273cf2e834ae26feda8eab6b41facd5b2177c911'
PROJECT_ID = 211563490203674704987853668231905189101
PROJECT_NAME = 'AbyssV01'

clean_parent = w / 'clean'
clean = clean_parent / BASE_NAME
source = out / (BASE_NAME + '.zip')
assert source.is_file(), f'missing baseline zip: {source}'
assert check.sha(source.read_bytes()) == BASE_SHA, 'baseline SHA mismatch'
clean_parent.mkdir(parents=True, exist_ok=True)
with zipfile.ZipFile(source) as z:
    assert z.testzip() is None
    z.extractall(clean_parent)

stage = w / 'stage' / FOLDER
p = stage / PROJECT_NAME
sc = p / check.SCRIPT
baseline = clean / 'Abyss0332'

if stage.exists():
    shutil.rmtree(stage)
shutil.copytree(baseline, p)

hdr = json.loads((p / 'header.project').read_bytes())
hdr.update(project_id=PROJECT_ID, project_name=PROJECT_NAME)
(p / 'header.project').write_text(json.dumps(hdr, ensure_ascii=False, indent=4), encoding='utf8')

for f in (w / 'src').glob('*.lua'):
    check.no_qa(f.name, f.read_bytes())
    shutil.copyfile(f, sc / f.name)

assert {x.name for x in sc.glob('*.lua')} >= {'buildings.lua', 'wall.lua', 'grove.lua', 'field_hud.lua', 'main.lua'}
assert not list(sc.rglob('abyss_*.*')), 'local config leaked into script dir'
assert not any(f.is_file() for f in sc.rglob('*.log')), 'log file leaked into script dir'

subprocess.run(['node', str(w / 'pack.cjs'), str(check.LIB), str(p.relative_to(w))], check=True)
shutil.copyfile(w / 'Play.cmd', stage / 'Play.cmd')
(stage / '先看这里.txt').write_text((w / 'play.txt').read_text(encoding='utf8'), encoding='utf-8-sig')

zpath = w / (FOLDER + '.zip')
with zipfile.ZipFile(zpath, 'w', zipfile.ZIP_DEFLATED, compresslevel=4) as z:
    for f in sorted(stage.rglob('*')):
        if f.is_file() or not any(f.iterdir()):
            z.write(f, f.relative_to(stage.parent).as_posix())

dst_parent = w / 'unzip'
dst = dst_parent / FOLDER
if dst.exists():
    shutil.rmtree(dst)
with zipfile.ZipFile(zpath) as z:
    assert z.testzip() is None
    z.extractall(dst_parent)

assert check.inventory(dst) == check.inventory(stage)
a = check.inventory(baseline)
b = check.inventory(dst / p.name)
gmp, = [k for k in b if k.endswith('.gmp')]
for f in set(a) | set(b):
    if f not in (gmp, 'header.project') and not f.startswith(check.SCRIPT):
        assert a[f] == b[f], f'unexpected file diff: {f}'

head, sections = check.parse(b[gmp])
h0, s0 = check.parse(a[gmp])
assert h0 == head and list(s0) == list(sections)
changed = [k for k in s0 if s0[k] != sections[k]]
assert changed == [88], f'unexpected GMP section diffs: {changed}'
hashes = check.script_hashes(sections[88][1])
check.match_scripts(hashes, b)
check.check_assets(b)
check.check_ground(sections, {k[len(check.ENTRY):]: v for k, v in b.items() if k.startswith(check.ENTRY)})
print('PASS L0 script_files', len(hashes), 'changed_sections', changed, 'ZIP_SHA256', check.sha(zpath.read_bytes()))

verify_py = w / 'verify.py'
if verify_py.is_file():
    subprocess.run([sys.executable, '-B', str(verify_py), str(dst / p.name / check.SCRIPT)], check=True)
