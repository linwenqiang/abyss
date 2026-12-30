"""Replay a verified static payload with only script segment 88 repacked."""
import hashlib,json,os,shutil,subprocess,sys
from pathlib import Path
from private_scene import instrument
from private_run import capture_session
from build import W,MAP,repack,check

def sha(data):
    return hashlib.sha256(data).hexdigest()

def capture(seed,tag,mode):
    trial=mode.startswith(('view-','plate-'))
    assert trial or mode in ('skins','range','before','after','4200','5500')
    assert __debug__ and tag.isdecimal() and seed.isdecimal()
    os.environ['ABYSS_TEST_SILENT']='1'
    p=W/'private'
    original=p/('AbyssV021_'+seed)
    proof=json.loads((p/(seed+'.json')).read_bytes())
    assert proof['release']=='10006'
    mp=original/MAP
    gmp,=mp.glob('*.gmp')
    assert sha(gmp.read_bytes())==proof['gmp']
    base=mode=='before'
    files={f.name:f.read_bytes() for f in (W/'src').glob('*.lua')}
    if base:
        folder=W.parents[2]/'outputs/V0.20/Y3-Abyss-V020/Native-10002'
        files={f.name:f.read_bytes() for f in (folder/'AbyssV020_10002'/MAP/'script').glob('*.lua')}
        assert {k:sha(v) for k,v in files.items()}==json.loads((folder/'build.json').read_bytes())['source']
        proof['reference']='10002'
    proof.update(commit=subprocess.check_output(['git','rev-parse','HEAD'],cwd=W,text=True).strip(),
                 source={k:sha(v) for k,v in files.items()},route=mode)
    scene='steady_scene.lua' if mode in ('before','after') else 'bench_scene.lua'
    if mode in ('range','skins'): scene=mode+'_scene.lua'
    if trial:
        scene='plate_scene.lua' if mode.startswith('plate-') else 'visibility_scene.lua'
        _,zoom,world,anchors=mode.split('-')
        assert zoom in ('4200','5500') and anchors in ('on','off')
        proof.update(seed=int(world),anchors=anchors=='on')
        files['camera_store.lua']=files['camera_store.lua'].replace(b'distance=5500, edge',b'distance='+zoom.encode()+b', edge')
    if mode in ('4200','5500'):
        src=files['camera_store.lua']
        assert src.count(b'distance=5500, edge')==1
        files['camera_store.lua']=src.replace(b'distance=5500, edge',b'distance='+mode.encode()+b', edge')
    instrument(files,W/scene,proof)
    lua=next((Path.home()/'.vscode/extensions').glob('actboy168.lua-debug-*/runtime/win32-x64/lua54/lua.exe'))
    subprocess.run([lua,'-e','assert(load(io.read("a")))'],input=files['main.lua'],check=True)
    root=p/('AbyssV021_'+tag)
    assert not root.exists()
    shutil.copytree(original,root)
    sc=root/MAP/'script'
    for f in sc.glob('*.lua'):
        if f.name not in files:
            assert base and f.name=='world_tags.lua'
            f.unlink()
    for name,data in files.items(): (sc/name).write_bytes(data)
    repack(root,gmp)
    data=(root/MAP/gmp.name).read_bytes()
    old,new=[check.parse(blob)[1] for blob in (gmp.read_bytes(),data)]
    assert [k for k in old if old[k]!=new[k]]==[88]
    proof['gmp']=sha(data)
    (p/(tag+'.json')).write_text(json.dumps(proof,indent=2),'utf8')
    dest=capture_session(tag)
    print(mode,dest,flush=True)
    assert (dest/'.complete').exists()
    log=(dest/'AbyssV02_90'/MAP/'script/.log/lua_player01_test_account1.log').read_text('utf8')
    if mode.isdecimal():
        assert 'LENS nominal='+mode in log and 'BENCH zoom='+mode in log
        print(next(line for line in log.splitlines() if 'LOAD_END count=' in line),flush=True)

if __name__=='__main__':
    os.chdir(W)
    for pair in sys.argv[2:]:
        tag,mode=pair.split(':')
        capture(sys.argv[1],tag,mode)
