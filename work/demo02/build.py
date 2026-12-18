from pathlib import Path
import shutil,json,hashlib,sys,subprocess
w=Path(__file__).resolve().parent
q=w/'qa'
base=w.parent/'demo01/Abyss01'
orig=w/'Abyss02'
assert not (q/'session.log').exists()
for path in ['cam/camera02.lua','deck/field_hud.lua']:
    shutil.copyfile(w/path,w/'src'/Path(path).name)
def digest(p):
    return {str(f.relative_to(p)):hashlib.sha256(f.read_bytes()).hexdigest().upper() for f in sorted(p.rglob('*')) if f.is_file()}
for name in ['Abyss02','Probe','Cold']:
    t=w/name
    shutil.copytree(base if name=='Abyss02' else orig,t,dirs_exist_ok=True)
    s=t/'maps/EntryMap/script'
    assert not any((s/'.log').iterdir())
    if t==orig:
        p=t/'header.project'
        data=json.loads(p.read_bytes())
        data.update(project_name='AbyssDemo02',project_id=211563490203674704987853668231905188173)
        p.write_text(json.dumps(data,indent=4,ensure_ascii=False)+'\n',encoding='utf8')
        for f in (w/'src').glob('*.lua'):shutil.copyfile(f,s/f.name)
    if name=='Probe':
        with (s/'main.lua').open('ab') as f:f.write(b'\n'+(q/'run.lua').read_bytes())
    if name!='Cold':
        subprocess.run(['node',str(w/'pack.cjs'),sys.argv[1],name],check=True)
    data=digest(t)
    assert len(data)==706
    if t==orig: expected=data
    else:
        diff=[k for k in data if data[k]!=expected[k]]
        assert len(diff)==(2 if name=='Probe' else 0)
        print(name,diff)
        (q/(name+'.hash')).write_text(''.join(v+' '+k+'\n' for k,v in data.items()),encoding='utf8')

