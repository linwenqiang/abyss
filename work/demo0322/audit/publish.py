"""Re-read published archive and runnable copy. Only extracted scripts are exercised offline."""
import json,sys,tempfile,zipfile,hashlib
from pathlib import Path
from check import DEMO,SCRIPT,inventory,sha
from run import A,run,lua,probe,manifest
from replay import replay
from shortcut import shortcut
from extra import exercise
from mutations import test as negative_controls
out=DEMO.parents[1]/'outputs'
paths=[x for x in sys.argv[1:] if x!='--zip-only']
archive=Path(paths[0]).resolve() if paths else out/'Y3-Abyss-Demo0322.zip'
with tempfile.TemporaryDirectory(dir=A) as td:
    with zipfile.ZipFile(archive) as z:
        names=z.namelist()
        assert len(names)==len(set(n.lower() for n in names))
        assert all(chr(92) not in n and ':' not in n and '..' not in n.split('/') and not n.startswith('/') for n in names)
        assert z.testzip() is None
        z.extractall(td)
    (base,)=Path(td).iterdir()
    assert base.is_dir() and base.name=='Y3-Abyss-Demo0322'
    assert {x.name for x in base.iterdir()}=={'Play.cmd','Abyss0322','先看这里.txt'}
    p=base/'Abyss0322'
    manual=(base/'先看这里.txt').read_text('utf-8-sig')
    assert manual==(DEMO/'play.txt').read_text('utf-8-sig') and all(key in manual for key in ('F7','F8','03.2.2'))
    rel=(base/'Play.cmd').read_bytes()
    prev=(out/'Y3-Abyss-Demo03/Play.cmd').read_bytes()
    assert rel==prev.replace(b'Abyss03',b'Abyss0322')
    assert not list(p.rglob('abyss_camera*')) and not list(p.rglob('abyss_checklist*'))
    print('ZIP SHA256',sha(archive.read_bytes()),'launcher OK. No local settings in archive.')
    live=out/base.name
    if "--zip-only" not in sys.argv:
        assert live.is_dir()
        shortcut(live)
        a=inventory(base)
        b=inventory(live)
        delta={k for k in a.keys()|b.keys() if a.get(k)!=b.get(k)}
        print('live vs archive',sorted(delta))
        assert delta<=set('Abyss0322/'+SCRIPT+f'abyss_camera_{i}.json' for i in [1,2])
        profiles=[json.loads(b[k]) for k in delta]
        assert profiles,"awaiting local preference migration"
        current=max(profiles,key=lambda t:t['seq'])
        actual=current.get('settings',current.get('A'))
        assert current['seq']==10 and current['version']==2
        assert actual==dict(distance=4200,edge=1,speed=3,center_ms=0,follow=1)
        assert current==json.loads((out/'Y3-Abyss-Demo0321/Abyss0321'/SCRIPT/'abyss_camera_2.json').read_bytes())
        print('PASS local copy only adds camera settings',actual)
    run(p)
    hud=manifest(p)
    for mode in ('local','sync'):
        exercise([lua,A/'events.lua',probe,mode,'main.lua','./?.lua','2560','1369','new'],hud,p)
    replay(p)
    negative_controls(p)
    print('PASS independent release offline audit')
