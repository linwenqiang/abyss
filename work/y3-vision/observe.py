"""Build only unless --run. No external keyboard, mouse or desktop capture."""
from pathlib import Path
import argparse, hashlib, json, re, shutil, subprocess, sys, uuid
import c05
from verify import verify, read

here = Path(__file__).resolve().parent
project = here.parents[1]
work = here/'runs'
screens = Path('E:/y3/games/2.0/game/LocalData/mcp_screenshots')
SCENES = {'c05': c05}

def need(ok,message):
    if not ok: raise RuntimeError(message)
def sha(f):return hashlib.sha256(f.read_bytes()).hexdigest().upper()
def inject(s,a,b):
    need(s.count(a)==1,'unexpected source: '+a)
    return s.replace(a,b)

def prepare(scene,index=None,near=None,offset=None,*,instrument=None):
    source=project/scene.SOURCE
    sys.path.insert(0,str(project/'work/demo0322/audit'))
    import check
    mp=Path('maps/EntryMap')
    g=next((source/mp).glob('*.gmp'))
    need(sha(g)==scene.SHA256,'source changed')
    tag='p0_'+uuid.uuid4().hex[:12]
    folder=work/tag
    root=folder/'AbyssV02_90'
    folder.mkdir(parents=True)
    print(folder,flush=True)
    shutil.copytree(source,root,ignore=shutil.ignore_patterns('.log','*.log'))
    sc=root/mp/'script'
    (sc/'.log').mkdir()
    if instrument is None:
        target,offset=scene.bind(sc,index,offset,inject)
        lua=(here/'observe.lua').read_text('utf8').replace('TARGET_UNIT',scene.TARGET)
        scene.install(sc,lua.replace('PREFIX',tag+'_').replace('NEAR',str(near)).replace('OFFSET',str(offset)),inject)
        settings=dict(schema=2,index=index,model_xy=target,near=near,offset=offset)
    else:
        settings=instrument(sc,tag)
    shutil.copyfile(here/'pack.cjs',folder/'pack.cjs')
    subprocess.run(['node','pack.cjs',str(check.LIB),root.name],cwd=folder,check=True)
    out=root/g.relative_to(source)
    a,old=check.parse(g.read_bytes())
    b,new=check.parse(out.read_bytes())
    need(a==b and old.keys()==new.keys() and {k for k in old if old[k]!=new[k]}=={88},'unexpected map edits')
    check.match_scripts(check.script_hashes(new[88][1]),{p.relative_to(root).as_posix():p.read_bytes() for p in sc.rglob('*') if p.is_file()})
    meta=dict(scene=scene.__name__,source=sha(g),build=sha(out),tag=tag,**settings)
    (folder/'manifest.json').write_text(json.dumps(meta,indent=2))
    return folder,meta
def collect(folder):
    log=(folder/'90.session').read_text()
    need('workWindows=0 empty=True closed=True' in log,'isolation unconfirmed')
    s=(folder/'AbyssV02_90/maps/EntryMap/script/.log/lua_player01_test_account1.log').read_text('utf8',errors='replace')
    need('ISOLATED_COMPLETE' in s and 'FRAME_ERROR' not in s,'scene incomplete')
    rows=re.findall(r'P0SHOT ([^\r\n]+)',s)
    print(*rows,sep='\n')
    need(len(rows)==4,'missing telemetry')
    (folder/'camera.txt').write_text('\n'.join(rows))
    lines=[line for line in s.splitlines() if any(key in line for key in ('P0SIZE ','P0SHOT ','P0MODEL ','ISOLATED_COMPLETE'))]
    (folder/'engine.txt').write_text('\n'.join(lines),'utf8')
    for i in range(1,5):
        src=screens/f'{folder.name}_{i:04d}.png'
        read(src)
        shutil.copyfile(src,folder/f'e{i}.png')

def compile_probe():
    out=here/'bin/app'
    subprocess.run(['dotnet','build','Probe.csproj','-p:UseSharedCompilation=false','-p:NuGetAudit=false','-o',str(out)],cwd=here,check=True)
    return out/'Probe.dll'

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--scene',choices=SCENES,default='c05')
    parser.add_argument('--prop',type=int)
    parser.add_argument('--near',type=int,choices=range(1000,4200,100),default=1800,metavar='1000..4100')
    parser.add_argument('--offset',type=int,help='near camera Y offset')
    parser.add_argument('--run',action='store_true')
    args=parser.parse_args()
    scene=SCENES[args.scene]
    dll=compile_probe()
    folder,m=prepare(scene,scene.DEFAULT_PROP if args.prop is None else args.prop,args.near,args.offset)
    if args.run:
        subprocess.run(['dotnet',str(dll),str(folder),m['build']],check=True)
        collect(folder)
        pairs=verify(folder)
        (folder/'pairs.json').write_text(json.dumps(pairs,indent=2))
        print('2K static checks passed. Review full frames and details separately.')


