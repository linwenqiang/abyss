from pathlib import Path
import sys, shutil, subprocess, hashlib, zipfile,json
w=Path(__file__).resolve().parent
out=w.parents[1]/'outputs'
sys.path.insert(0,str(w.parent/'demo0322/audit'))
import check
folder='Y3-Abyss-SandboxC1'
old='Y3-Abyss-Demo0332'
clean=w/'clean'/old
source=out/(old+'.zip')
assert check.sha(source.read_bytes())=='dca29dd7a587c26be6c575c0273cf2e834ae26feda8eab6b41facd5b2177c911'
with zipfile.ZipFile(source) as z:
    assert z.testzip() is None
    z.extractall(clean.parent)
stage=w/'stage'/folder
p=stage/'AbyssSandboxC1'
sc=p/check.SCRIPT
baseline=clean/'Abyss0332'
if not p.exists():
    shutil.copytree(baseline,p,ignore=lambda d,ls:['tune.lua','checklist.lua'] if Path(d).name=='script' else [])
hdr=json.loads((p/'header.project').read_bytes())
hdr.update(project_id=211563490203674704987853668231905189042,project_name='AbyssSandboxC1')
(p/'header.project').write_text(json.dumps(hdr,ensure_ascii=False,indent=4),encoding='utf8')
for f in (w/'src').glob('*.lua'):
    if f.name not in ('tune.lua','checklist.lua'):
        check.no_qa(f.name,f.read_bytes())
        shutil.copyfile(f,sc/f.name)
assert not (sc/'checklist.lua').exists() and not (sc/'tune.lua').exists()
assert {x.name for x in sc.glob('*.lua')} >= {'inspect_card.lua','range_ring.lua','main.lua'}
assert not list(sc.rglob('abyss_*.*')) and not any(f.is_file() for f in sc.rglob('*.log'))
packer=(w.parent/'v012/pack.cjs').read_text(encoding='utf8').replace('../v011/unzip/Y3-Abyss-Demo0331/Abyss0331','clean/Y3-Abyss-Demo0332/Abyss0332')
(w/'pack.cjs').write_text(packer,encoding='utf8')
subprocess.run(['node',w/'pack.cjs',check.LIB,p.relative_to(w)],check=True)
(stage/'Play.cmd').write_bytes((clean/'Play.cmd').read_bytes().replace(b'Abyss0332',b'AbyssSandboxC1'))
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
a=check.inventory(baseline)
b=check.inventory(dst/p.name)
gmp,=[k for k in b if k.endswith('.gmp')]
for f in set(a)|set(b):
    if f not in (gmp,'header.project') and not f.startswith(check.SCRIPT): assert a[f]==b[f]
head,sections=check.parse(b[gmp])
h0,s0=check.parse(a[gmp])
assert h0==head and list(s0)==list(sections)
assert [k for k in s0 if s0[k]!=sections[k]]==[88]
hashes=check.script_hashes(sections[88][1])
check.match_scripts(hashes,b)
check.check_assets(b)
check.check_ground(sections,{k[len(check.ENTRY):]:v for k,v in b.items() if k.startswith(check.ENTRY)})
print('PASS script files',len(hashes),'unchanged sections',len(s0)-1,'ZIP',check.sha(zpath.read_bytes()))
subprocess.run([sys.executable,'-B',w/'verify.py',dst/p.name/check.SCRIPT],check=True)
