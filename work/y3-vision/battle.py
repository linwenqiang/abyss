"""Isolated C05 tower event probe. No live run without --run."""
import argparse, shutil, subprocess
from timeline import export
from observe import here, prepare, inject, compile_probe, need, screens, c05

def instrument(sc,tag):
    tower=sc/'tower.lua'
    code=inject(tower.read_text('utf8'),'    w.ready=0','    w.ready=0\n    T.diagTower=w')
    line="                log.info(('[Tower] hit"
    code=inject(code,line,'                if T.diagHit then T.diagHit(w,u,hp,spec.damage,time) end\n'+line)
    tower.write_bytes(code.encode())
    token=','.join(map(str,bytes.fromhex(tag[3:11])))
    lua=(here/'battle.lua').read_text('utf8').replace('RUN_BYTES',token).replace('RUN_ID',tag).replace('PREFIX',tag+'_')
    c05.install(sc,lua,inject)
    return dict(schema='battle-1',wave=1,actors=['mast','bow','enemy','hero'])

def collect(folder):
    need('workWindows=0 empty=True closed=True' in (folder/'90.session').read_text(),'isolation')
    s=(folder/'AbyssV02_90/maps/EntryMap/script/.log/lua_player01_test_account1.log').read_text('utf8',errors='replace')
    lines=[r for r in s.splitlines() if any(k in r for k in ('P1','[Tower] hit','ISOLATED_COMPLETE','FRAME_ERROR'))]
    (folder/'engine.txt').write_text('\n'.join(lines),'utf8')
    need('ISOLATED_COMPLETE' in s and 'FRAME_ERROR' not in s,'scene incomplete')
    for src in screens.glob(folder.name+'_????.png'):
        shutil.copyfile(src,folder/f'e{int(src.stem[-4:])}.png')
    print('engine frames',len(list(folder.glob('e*.png'))),'window samples',len(list(folder.glob('p*.png'))))

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--run',action='store_true')
    args=parser.parse_args()
    dll=compile_probe()
    folder,m=prepare(c05,instrument=instrument)
    if args.run:
        subprocess.run(['dotnet',str(dll),str(folder),m['build']],check=True)
        collect(folder)
        export(folder)
