"""Bind the two private runs to the released scripts and export a local 2K viewer."""
from pathlib import Path
import sys,json,shutil,re,html
from PIL import Image,ImageStat
from evidence import sha
from ship_9701 import REPORT, VERSION, ROOT, HERE
release=ROOT/'outputs'/VERSION
build=json.loads((release/'build.json').read_bytes())
assert not any(json.loads((REPORT/'offline/checks.json').read_bytes()).values())
assert build['source']=={p.name:sha(p) for p in (HERE/'src').glob('*.lua')}
for key,tag in zip(('route','bench'),sys.argv[1:],strict=True):
    output=(HERE/f'c{tag}.log').read_bytes()
    folder=Path(output.decode('utf16' if output.startswith(b'\xff\xfe') else 'utf-8-sig').splitlines()[0])
    assert folder.parent in (HERE/'private',ROOT/'outputs/private-evidence')
    manifest=json.loads((folder/'proof.json').read_bytes())
    assert manifest['source']==build['source'] and manifest['release']=='9701'
    assert manifest['textures']==build['textures']
    repo='custom/CustomImportRepo.local/resource.repository'
    assert manifest['monsters'].keys()==build['monsters'].keys()
    assert all(value==build['monsters'][k] for k,value in manifest['monsters'].items() if k!=repo)
    # UI imports carry a new CreationTime on each build. All GUIDs, MD5s and other XML fields must match.
    def normalized(path,proof):
        assert sha(path)==proof['monsters'][repo]
        return re.sub(rb'<CreationTime>[0-9]+</CreationTime>',b'',path.read_bytes())
    assert normalized(HERE/'private'/('AbyssV017_'+tag)/repo,manifest)==normalized(release/'AbyssV017_9701'/repo,build)
    assert manifest['scene_sha256']==sha(HERE/manifest['scene'])
    assert build['mix']==sha(HERE/'private'/('runner'+tag)/'CampMix.cs')
    dest=REPORT/key
    dest.mkdir(exist_ok=True,parents=True)
    for f in ['90.session','proof.json','window.csv']:
        shutil.copyfile(folder/f,dest/f)
    session=(dest/'90.session').read_text()
    assert 'workWindows=0 empty=True closed=True' in session and 'mixer=memory' in session and 'PCM silent state=played' in session
    shutil.copyfile(folder/'AbyssV02_90/maps/EntryMap/script/.log/lua_player01_test_account1.log',dest/'engine.log')
    log=(dest/'engine.log').read_text('utf8')
    assert 'AUDIO_OFF' in log and not re.search(r'\[\s*error\s*\]|FRAME_ERROR|stack traceback|HUD_ERROR|PANEL_ERROR',log,re.I)
    shots=re.findall(r'P0SHOT (\d+) ([\d.]+) ',log)
    for i,_ in shots:
        for source in 'ew':
            name=source+i+'.png'
            shutil.copyfile(folder/name,dest/name)
            with Image.open(dest/name) as im:
                assert im.size==(2560,1440) and max(ImageStat.Stat(im).stddev)>8
                if source=='e' and int(i)<=2 and key=='route':
                    im.crop((28,1075,336,1424)).save(dest/('map'+i+'.png'))
    if key=='route':
        assert len(shots)==int(re.search(r'ISOLATED_COMPLETE ECO (\d+) win',log)[1])
        assert 'OUTPOST kit=疾锋+过载' in log and 'LOOT kind=eel O=1 L=1' in log
        assert re.search(r'CHAIN group=6 target=5 .*?hp=68.0->0.0',log)
        rows=re.findall(r'HABITAT seed=(\d+) group=(\d+) name=(\S+) x=(-?\d+) y=(-?\d+) resources=(\d+) guards=(\d+)',log)
        assert len(rows)==14 and rows[0][0]=='72' and rows[7][0]=='17'
        win=re.search(r'END round=2 result=win wave=\d+ t=([\d.]+) hero=(\d+)',log)
        seconds,health=win.groups()
        options=''.join(f'<option value="{i}">{i}　{float(t):.1f} 秒</option>' for i,t in shots)
        table=''.join(f'<tr><td>{a[2]} · {a[1]}</td><td>{a[3]}, {a[4]}　×{a[5]}</td><td>{b[3]}, {b[4]}　×{b[5]}</td></tr>' for a,b in zip(rows[:7],rows[7:]))
        print('\n'.join(line.split(']')[-1] for line in log.splitlines() if re.search('HABITAT|CHAIN group=|ALERT group=|OUTPOST kit|END round=',line)))
    else:
        hz,p95,p99,peak=re.search(r'LOAD_END count=30 frames=480 hz=([\d.]+) p95=([\d.]+) p99=([\d.]+) max=([\d.]+)',log).groups()
        assert 29<=float(hz)<=31
        print(hz,p95,p99,peak)
shutil.copyfile(HERE/'验收9701.md',REPORT/'验收报告.md')
template=(HERE/'9701.html').read_text('utf8')
for name in ('options','table','seconds','health','hz','p95','p99','peak'):
    template=template.replace('@'+name+'@',locals()[name])
(REPORT/'index.html').write_text(template.replace('@hash@',build['gmp']),'utf8')
