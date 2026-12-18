from pathlib import Path
import json,shutil
w=Path(__file__).resolve().parent
def prepare(name,probe=False):
    t=w/name
    if not t.exists():shutil.copytree(w.parent/'hunt/Duel',t)
    m=t/'maps/EntryMap'
    s=m/'script'
    assert not any((s/'.log').iterdir())
    project=t/'header.project'
    cfg=json.loads(project.read_bytes())
    cfg.update(project_name='AbyssDemo01',project_id=211563490203674704987853668231905188172)
    project.write_text(json.dumps(cfg,indent=4,ensure_ascii=False)+'\n',encoding='utf8',newline='\n')
    for f in (w/'ground/assets').iterdir():shutil.copyfile(f,m/f.name)
    for f in (w/'src/main.lua',w/'src/field_hud.lua',w/'target/pointer.lua'):
        shutil.copyfile(f,s/f.name)
    if probe:
        with (s/'main.lua').open('ab') as f:f.write(b'\n'+(w/'qa/run.lua').read_bytes())
prepare('Abyss01')
if (w/'qa/run.lua').is_file():prepare('RetryProbe',True)
