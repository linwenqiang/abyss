"""Screen for off-camera actors and invalid captures. Visibility still requires review."""
import csv,json,re,sys
from pathlib import Path
from PIL import ImageChops,ImageStat
from verify import check_session,read,require

def check(folder,roles=('hero',)):
    m=json.loads((folder/'manifest.json').read_text())
    check_session(folder,m)
    require(m['schema']=='route-1' and m['tag']==folder.name,'wrong run')
    times=[float(r[0]) for r in m['steps'] if r[1]=='shot']
    log=(folder/'engine.txt').read_text('utf8')
    raw=folder/'AbyssV02_90/maps/EntryMap/script/.log/lua_player01_test_account1.log'
    require('[error]' not in log.lower() and (not raw.exists() or '[error]' not in raw.read_text('utf8',errors='replace').lower()),'Lua runtime error')
    require('ISOLATED_COMPLETE' in log and 'FRAME_ERROR' not in log,'incomplete')
    shots=re.findall(r'P0SHOT (.+)',log)
    require(len(shots)==len(times)>0,'missing shot')
    first={}
    for row in csv.reader((folder/'window.csv').read_text().splitlines()):
        frame,i,_,w,h=map(int,row)
        require((w,h)==(2560,1440),'window')
        first.setdefault(i,f'p{frame:03}.png')
    results=[]
    for i,line in enumerate(shots,1):
        num,tag,t,phase,wave,alive,walls,x,y,d,w,h=line.split()
        require(int(num)==i and tag==m['tag'] and (w,h)==('2560','1440'),'identity or size')
        actors={}
        for a in re.findall(fr'ACTOR {i} (.+)',log):
            role,uid,model,wx,wy,sx,sy=a.split()
            require(role not in actors,'duplicate actor')
            actors[role]=dict(uid=int(uid),model=int(model),world=[float(wx),float(wy)],screen=[float(sx),float(sy)])
        for role in roles:
            require(role in actors,f'{i}: missing {role}')
            sx,sy=actors[role]['screen']
            require(0<=sx<2560 and 0<=sy<1440,f'{i}: {role} out of view')
        delta=ImageChops.difference(read(folder/f'e{i}.png'),read(folder/first[i]))
        mae=sum(ImageStat.Stat(delta).mean)/3
        require(mae<10,f'{i}: check inconsistent images')
        results.append(dict(time=float(t),phase=phase,wave=int(wave),alive=int(alive),walls=int(walls),
            camera=[float(x),float(y),int(d)],actors=actors,window=first[i],mae=round(mae,3)))
    return results

def export(f,roles):
    result=check(f,roles)
    (f/'route.json').write_text(json.dumps(result,indent=2))
    for r in result: print(r['time'],r['phase'],r['wave'],r['camera'],r['actors']['hero']['world'] if 'hero' in r['actors'] else '-',r['window'],r['mae'])

if __name__=='__main__':
    export(Path(sys.argv[1]),sys.argv[2:] or ['hero'])
