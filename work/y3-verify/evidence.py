"""Offline checks of the private Job, the input round trip and real image contents."""
import csv
from collections import defaultdict
import json
import re

import cv2
import numpy as np
from PIL import Image

from run import BASE, GMP, GUARD, COPY, LOG, MAP, artifacts, sha


class Incomplete(ValueError):
    """Missing, inconsistent or untrusted evidence is never a passing test."""


def require(test, why):
    if not test:
        raise Incomplete(why)


def fields(log, event):
    result=[]
    for body in re.findall(r'\b'+re.escape(event)+r' ([^\r\n]+)', log):
        row=dict(re.findall(r'(\w+)=([^\s]+)',body))
        require(row, f'malformed {event}')
        result.append(row)
    return result


def isolation(folder, meta, log):
    require(json.loads((folder/'checksums.json').read_bytes())==artifacts(folder),'capture checksum mismatch')
    require(meta['reference']==BASE and meta['source']==GMP and meta['guard']==GUARD and
            meta['release']=='9101' and meta['scene']=='suite' and meta['only_section']==88 and
            meta['assets']==221 and meta['scripts']==256, 'build or guard identity')
    require(meta['tag']==folder.name and re.fullmatch(r'p0_[a-f0-9]{16}',folder.name), 'run name')
    project = folder / COPY
    require(sha(folder/'engine.log')==sha(project/LOG),'source engine log changed')
    gmp, = (project/MAP).glob('*.gmp')
    require(sha(gmp)==meta['build'] and meta['build']!=GMP, 'GMP changed')
    session=(folder/'90.session').read_text('utf8')
    m=re.fullmatch(r'PRIVATE (Abyss30_[a-f0-9]{32}) input=(\S+) UI=0xff job=kill-on-close\n'
                   r'pid=([1-9]\d*) input=internal-scene-only\n'
                   r'driver=private-scene-directed-messages no-global-input nosound=1\n'
                   r'scans=([1-9]\d*) privateWindows=([1-9]\d*) workWindows=0 empty=True closed=True\n'
                   r'driverDesktopClosed=True\n',session)
    require(m and m[1]!=m[2], 'private desktop or cleanup not proven')
    require(log.count('ISOLATED_COMPLETE suite')==1 and log.count('RD_BEGIN mode=')==1
            and log.count('RD_END t=')==1 and 'RD_BEGIN mode='+meta['capture']+' ' in log
            and not re.search(r'\[\s*error\]|FRAME_ERROR|HUD_ERROR|PANEL_ERROR|LIST_ERROR', log,re.I),
            'incomplete scene or runtime exception')
    return {'pid':int(m[3]),'scans':int(m[4]),'private_windows':int(m[5]),
            'work_windows':0,'job_empty':True,'desktop_closed':True}


KEYS={27:'ESCAPE',32:'SPACE',54:'KEY_6',55:'KEY_7',71:'G',81:'Q',84:'T',86:'V',88:'X',112:'F1'}


def chronology(log):
    """A later retry must not supply the receipt for an earlier action."""
    pending=[]
    n=0
    last=0.
    for item in re.finditer(r'\b(LAB_INPUT|RD_KEY|RD_CURSOR|RD_BUTTON|RD_STATE) ([^\r\n]+)',log):
        event,body=item.groups()
        if event=='LAB_INPUT':
            require(not pending,'request overtook its predecessor')
            seq,op,_,_=body.split()
            n+=1
            require(int(seq)==n,'request sequence')
            pending=['RD_KEY'] if op=='key' else ['RD_CURSOR']
            if op in ('tap','rmb'):
                pending+=['down','up']
            pending+=['state']
            continue
        row=dict(re.findall(r'(\w+)=(\S+)',body))
        now=float(row['t'])
        require(now>=last,'engine receipt reordered')
        last=now
        if event=='RD_STATE':
            require(int(row['n'])==n,'state assigned to wrong step')
            if row['name'] in ('initial','builtA','builtB','strike','reset'):
                require(not pending,'fixture interrupted an input')
                continue
            event='state'
        if event=='RD_BUTTON':
            event=row['action']
        require(pending and pending.pop(0)==event,f'unexpected {event} for step {n}')
    require(n==36 and not pending,'input sequence incomplete')


def gestures(folder, owner, log, states):
    chronology(log)
    groups=defaultdict(list)
    clock=0
    with (folder/'input.csv').open(encoding='utf8') as f:
        for row in csv.reader(f):
            seq,t,op,x,y,msg,w,l,pid=row
            require(int(pid)==owner and int(t)>=clock,'input sender or clock')
            clock=int(t)
            groups[int(seq)].append((op,int(x),int(y),int(msg),int(w),int(l)))
    plan=re.findall(r'LAB_INPUT (\d+) (\w+) (\d+) (\d+)',log)
    require([int(p[0]) for p in plan]==list(range(1,37))==list(groups), 'missing or reordered gestures')
    observed_keys=[]
    observed_positions=[]
    observed_buttons=[]
    for n,op,x,y in plan:
        n,x,y=int(n),int(x),int(y)
        rows=groups[n]
        require(all(r[:3]==(op,x,y) for r in rows), f'wrong gesture {n}')
        for down,up in zip(rows[:2 if op=='key' else 18:2],rows[1:2 if op=='key' else 18:2]):
            require(down[5]&0xffff==1 and 0<down[5]>>16<=255 and up[5]==down[5]-(1<<30),
                    f'key press/release flags {n}')
        if op=='key':
            require([r[3:5] for r in rows]==[(256,x),(257,x)], f'key transitions {n}')
            observed_keys.append(KEYS[x])
        else:
            require(op in ('cursor','tap','rmb') and 0<=x<2560 and 0<=y<1440, 'invalid client input')
            expected=[ord(k) for k in 'P'+''.join('HIJKLNOU'[int(d)] for d in f'{x:04o}{y:04o}')]
            wire=[(m,k) for k in expected for m in (256,257)]
            require([r[3:5] for r in rows[:18]]==wire,f'coordinate packet {n}')
            observed_positions.append((x,y))
            buttons={'cursor':[], 'tap':[(513,1),(514,0)],'rmb':[(516,2),(517,0)]}[op]
            require([r[3:5] for r in rows[18:]]==[(512,0),*buttons] and
                    all(r[5]==x+(y<<16) for r in rows[18:]), f'button transitions {n}')
            if buttons:
                observed_buttons.extend([('LEFT' if op=='tap' else 'RIGHT',a,x,y) for a in ('down','up')])
    actual_keys=fields(log,'RD_KEY')
    actual_pos=fields(log,'RD_CURSOR')
    actual_buttons=fields(log,'RD_BUTTON')
    require([r['key'] for r in actual_keys]==observed_keys, 'keyboard receipts')
    require([(int(r['x']),int(r['y'])) for r in actual_pos]==observed_positions,'coordinate receipts')
    require([(r['button'],r['action'],int(r['x']),int(r['y'])) for r in actual_buttons]==observed_buttons,
            'synced button receipts')
    require([(r['n'],r['action']) for r in actual_buttons if r['widget']=='true']==[('1','down'),('5','down')],
            'wrong UI dispatch boundary')
    require([r['n'] for r in actual_keys]==[str(i+1) for i in range(len(observed_keys))] and
            [r['n'] for r in actual_pos]==[str(i+1) for i in range(len(observed_positions))] and
            [r['n'] for r in actual_buttons]==[str(i//2+1) for i in range(len(observed_buttons))],
            'receipt ordering')
    end,=fields(log,'RD_END')
    require((int(end['keys']),int(end['packets']),int(end['buttons']),int(end['ups']))==(15,21,13,13),
            'route counts')
    require(states['reset']['n']=='36','reset did not follow route')
    return dict(steps=len(plan),keys=len(observed_keys),packets=len(observed_positions),
                presses=len(observed_buttons)//2,raw_offscreen=sum(
                    int(v['rawX'])<0 or int(v['rawX'])>=2560 for v in actual_buttons if v['action']=='down'))


def stamp(rgb,tag,small=False):
    # 32 bits of run identity, checkpoint, logical sample, check byte.
    y,x=(7,4) if small else (37,316)
    cells=rgb[y,x:x+8*56:8,:]
    require(cells.shape==(56,3),'stamp bounds')
    r,g,b=cells.T
    hi=(r>205)&(g<70)&(b>135)
    lo=(r<55)&(g>185)&(b>135)
    require(np.all(hi|lo),'unreadable stamp colors')
    raw=np.packbits(hi,bitorder='little').tobytes()
    require(raw[:4]==bytes.fromhex(tag[3:11]),'image belongs to another run')
    crc=0
    for byte in raw[:6]:
        crc=(31*crc+byte)%251
    require(crc==raw[-1],'bad stamp checksum')
    return raw[4],raw[5]


def load_image(file,size):
    with Image.open(file) as im:
        require(im.format=='PNG' and im.size==size, f'wrong dimensions {file.name}')
        arr=np.array(im.convert('RGB'))
    sample=arr[::7,::7]
    require(float(sample.std())>6 and float(sample.mean())>8, f'blank frame {file.name}')
    return arr


ROIS={2:(1370,625,752,360),3:(1820,764,740,386),4:(1400,435,298,340),
      5:(1170,515,232,285),6:(1450,432,510,400)}
FULL=(0,0,2560,1440)
BATTLE=(1490,520,650,296)
NAMES='start tooltip price built center impact reset'.split()


class Images:
    def __init__(self,folder,meta,log):
        self.folder=folder
        self.mode=mode=meta['capture']
        require(mode in ('legacy','paired','fast'),'unsupported mode')
        self.burst=[]
        self.tiles={}
        self.mads={}
        self.anchor={}
        self.orphans=[]
        self.bytes=self.pixels=self.count=self.print_ms=self.encode_ms=0
        self.tag=meta['tag']
        self.names=set()
        shots=re.findall(r'P0SHOT (\d+) ([\d.]+) (\d+) (\d+) (\w+) (\w+) ([-\d.]+) ([-\d.]+) (\d+)',log)
        require(len(shots)==len(NAMES),'missing shot requests')
        times=[]
        for i,(index,t,w,h,name,kind,cx,cy,distance) in enumerate(shots,1):
            require(int(index)==i and name==NAMES[i-1] and (w,h,distance)==('2560','1440','42'),
                    'viewport, phase or camera distance')
            require(kind==('roi' if mode=='fast' and i in ROIS else 'full'), 'capture plan')
            require(abs(float(cx)-(-425 if i in (5,6) else -260))<=5 and abs(float(cy)-105)<=5, 'camera focus')
            times.append(float(t))
        require(all(a<b for a,b in zip(times,times[1:])), 'shot clock')
        with (folder/'windows.csv').open(encoding='utf8') as f:
            rows=list(csv.reader(f))
        self.rows=rows
        self.named={}
        last=passive=0
        for line in rows:
            key=line[0]
            i,t,sampled,saved,x,y,w,h,cw,ch=map(int,line[1:])
            require(re.fullmatch(r'(?:w[1-7]|[bp]\d{3})',key) and key not in self.named,'window identity')
            require(last<=t<=sampled<=saved and (cw,ch)==(2560,1440),'capture clock or area')
            last=saved
            self.print_ms+=sampled-t
            self.encode_ms+=saved-sampled
            self.named[key]=(x,y,w,h)
            if key[0]=='p':
                passive+=1
                require(mode=='legacy' and (x,y,w,h)==FULL and key==f'p{passive:03}' and
                        i==len(self.anchor),'unexpected legacy poll')
                with Image.open(self.register(key+'.png',FULL[2:])) as im:
                    require(im.size==FULL[2:] and im.format=='PNG','invalid legacy sample')
                    im.verify()
                continue
            area=BATTLE if key[0]=='b' else (ROIS.get(i,FULL) if mode=='fast' else FULL)
            require((x,y,w,h)==area,'crop dimensions')
            p=self.register(key+'.png',(w,h))
            rgb=load_image(p,(w,h))
            if area!=FULL:
                witness=load_image(self.register(key+'-stamp.png',(450,15)),(450,15))
                phase,tick=stamp(witness,self.tag,True)
            else:
                phase,tick=stamp(rgb,self.tag)
            if key[0]=='b':
                require(mode!='legacy' and i==5,'unexpected burst')
                if phase==5 and tick>0:
                    self.burst.append((tick,key,rgb))
                else:
                    require((phase,tick) in ((5,0),(6,0)),'burst from wrong phase')
                    self.orphans.append(key)
                continue
            require(key==f'w{i}' and (phase,tick)==(i,0),'window stamp phase mismatch')
            if area==FULL:
                engine=load_image(self.register(f'e{i}.png',(w,h)),(w,h))
                require(stamp(engine,self.tag)==(i,0),'engine stamp phase mismatch')
                mad=sum(cv2.mean(cv2.absdiff(engine,rgb))[:3])/3
                require(mad<10,'independent window diverges from engine')
                self.mads[i]=round(mad,4)
            if i in ROIS:
                rx,ry,rw,rh=ROIS[i]
                self.tiles[i]=rgb[ry-y:ry-y+rh,rx-x:rx-x+rw].copy()
            self.anchor[i]=key
        require(list(self.anchor)==list(range(1,8)),'incomplete checkpoint series')
        require(mode!='legacy' or passive>=20,'legacy timing requires continuous capture')
        require({p.name for p in folder.glob('*.png')}==self.names,'missing or extra frame')
        ids=[i for i,_,_ in self.burst]
        require(all(a<=b for a,b in zip(ids,ids[1:])),'out-of-order burst')

    def register(self,name,size):
        p=self.folder/name
        require(p.is_file() and not p.is_symlink() and name not in self.names,name)
        self.names.add(name)
        self.bytes+=p.stat().st_size
        self.pixels+=size[0]*size[1]
        self.count+=1
        return p

    def crop(self,shot,x,y,w,h):
        left,top,width,height=ROIS[shot]
        x,y=round(x)-left,round(y)-top
        w,h=round(w),round(h)
        require(0<=x<x+w<=width and 0<=y<y+h<=height,'object outside ROI')
        return self.tiles[shot][y:y+h,x:x+w].astype(np.int16)

    def metrics(self):
        return dict(image_bytes=self.bytes,stored_pixels=self.pixels,files=self.count,
                    legacy_polls=sum(k.startswith('p') for k in self.named),
                    paired=len(self.mads),pair_mad=self.mads,burst=len(self.burst),
                    unpaired_boundary=self.orphans,print_ms=self.print_ms,encode_ms=self.encode_ms)
