"""Build a fresh trial, diagnostic clone or launch relay. No live execution by default."""
from import_b4 import ROOT,HERE,OUT,idle,shell
from pathlib import Path
import hashlib, json, shutil, subprocess, sys, uuid, xml.etree.ElementTree as ET
sys.path.insert(0,str(ROOT/'work/v04'))
import build
from ship_9201 import RELAY
BASE=ROOT.parent/'outputs/V0.12/Y3-Abyss-V012/Native-9201'
NATIVE=OUT/'Y3-Abyss-BoneWhale/Native-9501'
NAME='AbyssV014_9501'
MAP=Path('maps/EntryMap')
REPO=Path('custom/CustomImportRepo.local/resource.repository')
def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def collision_table(root):
    import struct, msgpack, zstandard
    path,=(root/MAP).glob('*.gmp')
    data=path.read_bytes()
    _,parts=build.check.parse(data)
    editor=json.loads(build.check.unpack(parts[25880]))
    runtime=msgpack.unpackb(build.check.unzip(parts[25880][2]),strict_map_key=False)
    triggers=build.check.unpack(parts[20])
    assert 520022 not in runtime
    for key,src,r in [(520022,520020,330/94),(520010,520010,50/128)]:
        fields=dict(key=key,uid=str(key),_ref_=key,collision_radius_2=r,dynamic_collision_r=1.)
        editor[str(key)]=dict(editor[str(src)],**fields)
        runtime[key]=dict(runtime[src],**fields)
        triggers['trigger_dict'][key]=triggers['trigger_dict'][src]
        (root/MAP/f'editor_table/editorunit/{key}.json').write_text(json.dumps(editor[str(key)],indent=4),'utf8')
    def encode(v):
        return zstandard.ZstdCompressor().compress(msgpack.packb(v,use_bin_type=True))
    parts[20]=(0,encode(triggers),None)
    parts[25880]=(1,encode(json.dumps(editor,indent=4)),encode(runtime))
    header=bytearray(data[:48])
    body=bytearray()
    for k,(flag,chunk,aux) in parts.items():
        header.extend(struct.pack('>HI',k,len(chunk)|(flag<<31)))
        body.extend(chunk)
        if aux is not None:
            body.extend(struct.pack('>I',len(aux))+aux)
    struct.pack_into('>I',header,18,len(header)+len(body)-46)
    path.write_bytes(header+body)

def assemble(folder,source):
    base=BASE/'AbyssV012_9201'
    stamp=json.loads((BASE/'build.json').read_bytes())
    assert sha(next((base/MAP).glob('*.gmp')))==stamp['gmp']
    root=folder/NAME
    shutil.copytree(base,root,ignore=shutil.ignore_patterns('.log','*.log','abyss_*.*'))
    sc=root/MAP/'script'
    (sc/'.log').mkdir()
    header=root/'header.project'
    data=json.loads(header.read_bytes())
    data.update(project_name=NAME,project_id=211563490203674704987853668231905199501)
    header.write_text(json.dumps(data),'utf8')
    assert 'workWindows=0 empty=True closed=True' in (source/'editor.session').read_text()
    ids=json.loads((source/'ids.json').read_bytes())
    editor=source/'AbyssV02_editor'
    repo=ET.parse(root/REPO)
    seen={i.findtext('GUID') for i in repo.findall('.//Item')}
    for key,mid in ids.items():
        files=[Path('editor_table')/name/f'{mid}.json' for name in ('model','editormodel','resmodel')]
        dirs=[editor/'custom/Char'/str(mid)]
        for item in ET.parse(editor/REPO).findall('.//Item'):
            if item.findtext('Package')!=f'custom_model/{mid}':continue
            guid=item.findtext('GUID')
            assert guid not in seen
            seen.add(guid)
            repo.find('Items').append(item)
            directory,=(editor/REPO.parent).glob('*/*/{'+guid+'}')
            dirs.append(directory)
        assert len(dirs)>1
        xml=''.join(f.read_text('utf8') for d in dirs for f in d.rglob('resource.xml'))
        if key=='B4':assert all(v in xml for v in ['T4H_B4H','tBaseMap','tNormalMap','tMixMap'])
        files.extend(f.relative_to(editor) for d in dirs for f in d.rglob('*') if f.is_file() and f.suffix!='.org')
        for f in files:
            assert not (root/f).exists() and f.suffix not in ('.blend','.fbx','.tga')
            (root/f).parent.mkdir(exist_ok=True,parents=True)
            shutil.copyfile(editor/f,root/f)
            if key=='B4' and f.parent.name=='editormodel':
                import math
                row=json.loads((root/f).read_bytes())
                row['yaw']=-math.pi/2
                (root/f).write_text(json.dumps(row,indent=4),'utf8')
            stamp['monsters'][f.as_posix()]=sha(root/f)
    repo.write(root/REPO,encoding='utf-8',xml_declaration=True)
    stamp['monsters'][REPO.as_posix()]=sha(root/REPO)
    deps=root/MAP/'cloudresdependence.json'
    data=json.loads(deps.read_bytes())
    data['editor_model']['items'].extend(ids.values())
    deps.write_text(json.dumps(data),'utf8')
    for f in ['main.lua','whale_motion.lua','whale_fx.lua']:
        shutil.copyfile(HERE/f,sc/f)
    (sc/'whale_assets.lua').write_text('return {B4=%d,wave=%d}'%(ids['B4'],ids['wave']))
    build.repack(root,next((base/MAP).glob('*.gmp')))
    collision_table(root)
    shutil.copyfile(BASE/'Play.cmd',folder/'Play.cmd')
    (folder/'QuitSession.ps1').write_text((BASE/'QuitSession.ps1').read_text('utf8').replace(base.name,NAME),'utf8')
    stamp.update(release='9501',commit=subprocess.check_output(['git','rev-parse','HEAD'],cwd=HERE,text=True).strip(),
        gmp=sha(next((root/MAP).glob('*.gmp'))),source={p.name:sha(p) for p in sc.glob('*.lua')})
    (folder/'build.json').write_text(json.dumps(stamp,indent=2))
    print('GMP',stamp['gmp'],flush=True)

def guard():
    origin=ROOT/'work/y3-vision'
    dest=OUT/'probe'
    dest.mkdir(exist_ok=True,parents=True)
    for f in ['Window.cs','Private30.cs','Probe.csproj']:
        code=(origin/f).read_text('utf8').replace('AbyssV012_9201',NAME).replace('9201','9501')
        code=code.replace('BOOT V0.12','BOOT B4').replace('wood=8 wave=1 prep=24','B4 START').replace('wood=8 prep=24','B4')
        code=code.replace('TickCount64+350','TickCount64+65')
        code=code.replace('Thread.Sleep(60);','Thread.Sleep(32);')
        code=code.replace('if(Environment.TickCount64 < next && shot==last)return; last=shot;',
            'bool paired=shot!=last; if(Environment.TickCount64 < next && !paired)return; last=shot;')
        code=code.replace('TickCount64+65','TickCount64+45')
        code=code.replace('bmp.Save(Path.Combine(folder,$"p{++samples:D3}.png"),System.Drawing.Imaging.ImageFormat.Png);',
            'if(paired) bmp.Save(Path.Combine(folder,$"p{++samples:D3}.png"),System.Drawing.Imaging.ImageFormat.Png); else bmp.Save(Path.Combine(folder,$"p{++samples:D3}.jpg"),System.Drawing.Imaging.ImageFormat.Jpeg);')
        (dest/f).write_text(code,'utf8')
    subprocess.run(['dotnet','build','Probe.csproj','-o','app'],cwd=dest,check=True)

def capture(folder,smoke=False):
    run=OUT/('p0_'+uuid.uuid4().hex[:10])
    print(run,flush=True)
    root=run/(NAME if smoke else 'AbyssV02_90')
    shutil.copytree(folder/NAME,root)
    sc=root/MAP/'script'
    args=[]
    if smoke:
        entry=run/'Play.cmd'
        shutil.copyfile(folder/'Play.cmd',entry)
        relay=run/'QuitSession.ps1'
        code=(folder/relay.name).read_text('utf8').replace('Start-Process -FilePath','Write-AbyssLaunchRequest -FilePath')
        assert 'Start-Process' not in code
        relay.write_text(RELAY+code.replace('        Watch-AbyssSession','        return\n        Watch-AbyssSession'),'utf8')
        args=['--launch-9501',sha(entry).upper(),sha(relay).upper()]
    else:
        main=sc/'main.lua'
        probe=(HERE/'probe.lua').read_text('utf8').replace('PREFIX',run.name)
        main.write_text(main.read_text('utf8').replace('-- PRIVATE_READBACK',probe),'utf8')
        build.repack(root,next((folder/NAME/MAP).glob('*.gmp')))
    import time
    while True:
        try: idle(); break
        except RuntimeError: time.sleep(20)
    subprocess.run(['dotnet',OUT/'probe/app/Probe.dll',run,sha(next((root/MAP).glob('*.gmp'))).upper(),*args],check=True)
    assert 'workWindows=0 empty=True closed=True' in (run/('9501.session' if smoke else '90.session')).read_text()
    if not smoke:
        for f in Path('E:/y3/games/2.0/game/LocalData/mcp_screenshots').glob(run.name+'*.png'):
            shutil.copyfile(f,run/('e'+f.name[len(run.name):]))
if __name__=='__main__':
    if '--guard' in sys.argv:guard()
    if '--build' in sys.argv:assemble(NATIVE,Path(sys.argv[sys.argv.index('--build')+1]).resolve())
    if '--capture' in sys.argv:capture(NATIVE)
    if '--smoke' in sys.argv:capture(NATIVE,True)
