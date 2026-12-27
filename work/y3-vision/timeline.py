"""Read C05 battle evidence. A decoded HUD state is not a render-frame timestamp."""
import csv, json, math, re
from pathlib import Path
import c05
from verify import read, require

ROLES=('mast','bow','enemy','hero')
MODELS=(134256050,134243132,211071,134255026)

def decode(image,tag):
    raw=bytearray(6)
    for j in range(48):
        r,g,b=image.getpixel((312+12*j,44))[:3]
        if r>205 and g<70 and b>135:
            raw[j//8] |= 1<<(j%8)
        elif not (r<55 and g>185 and b>135):
            raise ValueError('unreadable marker')
    require(raw[:4]==bytes.fromhex(tag[3:11]),'wrong run')
    check=0
    for byte in raw[:5]:
        check=(check*31+byte)%251
    require(check==raw[5] and raw[4]>0,'damaged marker')
    return raw[4]

def parse(log,tag):
    for action in ('ARM','BEGIN','END'):
        require(log.count('P1'+action+' '+tag)==1,'run identity')
    require('ISOLATED_COMPLETE' in log and 'FRAME_ERROR' not in log,'scene incomplete')
    block=log.split('P1BEGIN '+tag)[1].split('P1END '+tag)[0]
    states,events,requests=[],[],[]
    for line in block.splitlines():
        m=re.search(r'\bP1(STATE|HIT|REQ) (.*)',line)
        if not m: continue
        kind,row=m[1],m[2].split()
        n,t=int(row[0]),float(row[1])
        if kind=='STATE':
            require(n==len(states)+1 and len(row)==42,'state sequence')
            require(row[3:7]==['1','fight','2560','1440'] and row[9]=='42','scene or size')
            require(int(row[2])==len(events) and (not states or 0<=t-states[-1]['t']<=.101),'time gap')
            objects={}
            for j,role in enumerate(ROLES):
                start=10+8*j
                uid,key,model=map(int,row[start:start+3])
                x,y,u,v,hp=map(float,row[start+3:start+8])
                require(model==MODELS[j] and uid>0,'model identity')
                require(not states or states[0]['objects'][role]['id']==uid,'instance changed')
                require(all(math.isfinite(k) for k in (x,y,u,v,hp)) and 0<=u<2560 and 0<=v<1440,'projection')
                objects[role]=dict(id=uid,key=key,model=model,x=x,y=y,px=u,py=round(1440-v,2),hp=hp)
            require(len({o['id'] for o in objects.values()})==4,'duplicate object')
            require(objects['enemy']['hp']==(events[-1]['after'] if events else 162),'health continuity')
            camera=list(map(float,row[7:9]))
            if n>1: require(camera==[65,105],'camera drift')
            states.append(dict(n=n,t=t,hits=len(events),camera=camera,objects=objects))
        elif kind=='HIT':
            mast,bow,target,base=map(int,row[2:6])
            before,after=map(float,row[6:8])
            pre=int(row[8])
            require(pre==len(states) and pre>0 and n==len(events)+1,'event order')
            obj=states[-1]['objects']
            require([mast,bow,target]==[obj[k]['id'] for k in ROLES[:3]],'wrong attacker or target')
            require(before==obj['enemy']['hp'] and before-after==base==15,'damage mismatch')
            events.append(dict(n=n,t=t,mast=mast,bow=bow,target=target,base=base,before=before,after=after,pre=pre,post=pre+1))
        else:
            require(n==len(requests)+1 and int(row[2])==len(states) and 0<=t-states[-1]['t']<.11,'request order')
            requests.append(dict(n=n,t=t,state=int(row[2])))
    hits=re.findall(r'\[Tower\] hit t=([\d.]+) target=(\d+) base=(\d+) actual=([\d.]+)',block)
    require(len(hits)==len(events)==4 and len(requests)==5,'incomplete burst')
    for e,(time,target,base,actual) in zip(events,hits):
        require(abs(float(time)-e['t'])<.001 and int(target)==e['target'] and int(base)==e['base']==float(actual),'tower log mismatch')
        a,b=states[e['pre']-1:e['post']]
        require(b['t']==e['t'] and a['hits']+1==b['hits']==e['n'] and b['objects']['enemy']['hp']==e['after'],'event linkage')
        enemy=b['objects']['enemy']
        tower=b['objects']['bow']
        e['range']=round(math.hypot(enemy['x']-tower['x'],enemy['y']-tower['y']),2)
        require(e['range']<=600.02,'outside tower range')
    return states,events,requests

def verify_battle(folder):
    meta=json.loads((folder/'manifest.json').read_text())
    tag=meta['tag']
    require(meta['schema']=='battle-1' and meta['scene']=='c05' and meta['source']==c05.SHA256 and re.fullmatch('p0_[a-f0-9]{12}',tag),'unknown build')
    require(re.fullmatch('[A-F0-9]{64}',meta['build']),'bad build digest')
    session=(folder/'90.session').read_text().strip()
    require(re.fullmatch(r'PRIVATE (\S+) input=(?!\1 )[^\n]+ UI=0xff job=kill-on-close\npid=[1-9]\d* input=internal-scene-only\nscans=[1-9]\d* privateWindows=[1-9]\d* workWindows=0 empty=True closed=True',session),'isolation')
    states,events,requests=parse((folder/'engine.txt').read_text('utf8'),tag)
    windows,engine,excluded=[],[],[]
    tick,req=0,0
    for k,row in enumerate(csv.reader((folder/'window.csv').read_text().splitlines()),1):
        i,q,t,w,h=map(int,row)
        require(i==k and tick<t and req<=q<=5 and (w,h)==(2560,1440),'window record')
        tick,req=t,q
        path=folder/f'p{i:03}.png'
        img=read(path)
        try: n=decode(img,tag)
        except ValueError as error:
            if windows or q or str(error)!='unreadable marker': raise
            excluded.append(path.name)
            continue
        require(n<=len(states) and (not windows or windows[-1]['state']<=n),'window order')
        windows.append(dict(file=path.name,state=n,tick=t,request=q))
    require(windows and req==5,'no window coverage')
    for r in requests:
        path=folder/f"e{r['n']}.png"
        img=read(path)
        n=decode(img,tag)
        require(n<=len(states),'unknown marker')
        state=states[n-1]
        require(state['hits']==r['n']-1 and abs(state['t']-r['t'])<.2,'wrong event or stale engine sample')
        candidates=[j for j,v in enumerate(windows) if states[v['state']-1]['hits']==state['hits']]
        require(candidates,'missing window phase')
        match=min(candidates,key=lambda j:abs(windows[j]['state']-n))
        delta=round((states[windows[match]['state']-1]['t']-state['t'])*1000)
        require(abs(delta)<=450,'window sample too far')
        first=next((j for j,v in enumerate(windows) if v['request']==r['n']),None)
        require(first is not None,'missing first sample after request')
        engine.append(dict(file=path.name,state=n,request=r,window=match,first=first,delta=delta,exact=windows[match]['state']==n))
    return dict(meta=meta,states=states,events=events,engine=engine,windows=windows,excluded=excluded)

def export(folder):
    data=verify_battle(folder)
    payload=json.dumps(data,ensure_ascii=True,indent=2)
    template=Path(__file__).with_name('battle.html').read_text('utf8')
    (folder/'timeline.json').write_text(payload,'utf8')
    (folder/'index.html').write_text(template.replace('__BATTLE__',payload.replace('<',r'\u003c')),'utf8')
    print(folder/'index.html')

if __name__=='__main__':
    import sys
    if sys.argv[1]=='--export':
        export(Path(sys.argv[2]))
    else:
        data=verify_battle(Path(sys.argv[1]))
        print(len(data['states']),data['events'],data['engine'],data['excluded'])
