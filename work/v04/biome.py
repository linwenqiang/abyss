"""Opt-in, offline asset bake for three Native-9901 ecological studies."""
import os, json
from pathlib import Path
import numpy as np
from PIL import Image
import cv2
from functools import lru_cache

V=int(os.getenv('ABYSS_BIOME','0'))
assert 0<=V<=3
ROOT=Path(__file__).resolve().parents[2]
OUT=ROOT/'outputs/V0.20-holistic-biomes'/f'v{V}'
CACHE=Path(__file__).parent/'private'/f'biome{V}'
fog=[.052,.047,.056,.050][V]
grade=[1,.96,.91,.94][V]
color=[[47,78,112,1],[42,76,118,1],[38,76,75,1],[55,69,102,1]][V]
bloom=[.65,.57,.48,.52][V]
if (Path(__file__).parent/'src/fusion_layout.lua').exists() and not V:
    fog,grade,color,bloom=.049,.95,[44,73,102,1],.52

def source(files):
    if not V:return files
    k='field_environment.lua'
    for a,b in zip(['1280,255,90,32','1060,255,100,45','570,44,157,236'],[
        ['1310,255,104,42','1080,255,117,54','625,52,176,244'],
        ['1370,255,124,53','1140,255,128,58','545,65,183,171'],
        ['1350,255,133,65','1150,255,122,59','590,74,134,218']][V-1]):
        assert a.encode() in files[k]
        files[k]=files[k].replace(a.encode(),b.encode())
    k='grove.lua'
    # Native outlines trace every triangle, including the contact sheet.
    # The vein uses its bright mineral facets and the existing overhead labels instead.
    files[k]=b''.join(line for line in files[k].splitlines(keepends=True) if b'if rich then u:set_outlined_color' not in line)
    for a,b in [('u:replace_model(woodCfg.model)','u:replace_model(rich and 134293116 or woodCfg.model)'),
                ('n.empty=t end','n.empty=t; if n.u then n.u:replace_model(134293117) end end'),
                ('n.empty = t end','n.empty = t; if n.u then n.u:replace_model(134293117) end end'),
                ('woodCfg.stock, woodCfg.stock, nil','woodCfg.stock, woodCfg.stock, nil\n            if n.u then n.u:replace_model(woodCfg.model) end')]:
        assert files[k].count(a.encode())==1
        files[k]=files[k].replace(a.encode(),b.encode())
    return files

def ground():
    d=Path(__file__).parent/'field'
    def read(n,s):return np.array(Image.open(d/f'{n}_{s}.png').convert('RGB'),dtype='f')
    y,x=(np.indices((1024,1024),dtype='f')+.5)/1024
    wave=lambda a:np.sin(2*np.pi*a)
    u=x+.027*wave(x+2*y)+.009*wave(6*x-4*y)
    v=y+.034*wave(2*x-y)+.012*wave(4*x+3*y)
    moss=.5+.5*np.tanh(1.45*wave(3*u+v+.12)+.75*wave(2*v-u)+.25*wave(7*u-4*v))
    a,b=np.array([[[26,56,81],[49,65,69]],[[27,55,67],[52,69,53]],[[34,51,75],[66,64,60]]][V-1])
    base=read('Shelf','d')
    rng=np.random.default_rng(2026+V)
    def noise(n):
        q=rng.normal(size=(n,n)).astype('f')
        return cv2.remap(q,x*n,y*n,cv2.INTER_CUBIC,borderMode=cv2.BORDER_WRAP)
    def seam(z):return np.abs(z-np.round(z))
    if V==3:
        p=y*14+x*3+.012*noise(14)
        q=x*10-y*2+.5*(np.floor(p)%2)+.012*noise(12)
        groove=np.minimum(seam(p),seam(q))
    else:
        p=u*10+v*4+.08*noise(15)
        q=v*12-u*3+.09*noise(18)
        groove=np.minimum(seam(p),seam(q))
    wet=np.exp(-groove*32)
    h=1-wet+.09*noise(65)+.024*noise(320)
    if V==2:h=.47*h+.2*noise(43)+.14*noise(98)
    dx,dy=[np.roll(h,1,k)-np.roll(h,-1,k) for k in (1,0)]
    albedo=base+[0.,0.,0.]+a-[13,44,62]+(b-a)*moss[...,None]+(3.8*h-3.2+1.65*noise(9)-6*wet)[...,None]
    norm=read('Shelf','n')
    norm[:,:,:2]+=np.stack([dx,dy],2)*50
    norm[:,:,2]=128+np.sqrt(np.maximum(0,127**2-np.sum((norm[:,:,:2]-128)**2,2)))
    mix=read('Shelf','m')
    mix[:,:,0]=202-73*wet-14*moss
    mix[:,:,1]=6+wet*5
    r=np.abs((np.arange(2048,dtype='f')+.5-1024)*60/2048)
    w=np.clip((np.maximum(r[:,None],r[None,:])-20)/8,0,1)
    w=(w*w*(3-2*w))[...,None]
    def rgb(x):return np.clip(np.rint(x),0,255).astype('uint8')
    for s,m in zip('dnm',[albedo,norm,mix]):
        t=rgb(m)
        sheet=read('AbyssBasalt',s)
        inner=rgb(sheet*(1-w)+np.tile(t,(2,2,1))*w)
        Image.fromarray(t).save(CACHE/f'Shelf_{s}.png')
        Image.fromarray(inner).save(CACHE/f'AbyssBasalt_{s}.png')
        if s=='d':
            Image.fromarray(np.tile(t,(3,3,1))).save(OUT/'mosaic.png')
            l=t@[.2126,.7152,.0722]
            stats=[]
            for z in [l,l.T]:
                stats.append([abs(z[0]-z[-1]).mean()]+[np.vstack((z[:n],z[-n:])).mean()-np.vstack((z[n:3*n],z[-3*n:-n])).mean() for n in (8,16,32,48)])
            print('seams',stats)
            assert np.abs(stats).max()<3
            (OUT/'seams.json').write_text(json.dumps(stats))

# Atlas rows: bedrock, split edge, crown, growth, heartwood, metal, vein, shade.
def atlas():
    colors=[
        ['193346','375974','427396','735ba3','614631','bb8645','43d4de','8edbef'],
        ['1a3339','405959','387059','5a8750','5d402f','b98950','56bba2','99dd8a'],
        ['1e3048','465771','2d526b','385774','5d493b','ae834e','c59955','f3cc7f']][V-1]
    rng=np.random.default_rng(156)
    y,x=np.indices((512,512))
    u,v=(x%128-63.5)/64,(y%128-63.5)/64
    k=y//128*4+x//128
    noise=lambda n:cv2.resize(rng.normal(size=(n,n)),(512,512),interpolation=cv2.INTER_CUBIC)
    grain=noise(30)*.083+noise(107)*.045+noise(480)*.028
    grain+=.07*np.sin(15*v+noise(16)*2)
    rgb=np.array([list(bytes.fromhex(c)) for c in colors*2])[k]*(1+grain[...,None]+.14*v[...,None])
    base=np.ones((512,512,4))*255
    base[:,:,:3]=rgb
    r=np.hypot(u,v)
    mask=np.clip((.95-r)/.54,0,1)
    mask=mask*mask*(3-2*mask)
    # Radial contact sheet. Feather through both the coverage and colour channels.
    for cell,tint in [(8,[39,59,76]),(9,[70,91,112]),(10,[39,58,78])]:
        edge=1-.68*mask+.42*grain
        base[k==cell,:3]=(np.array(tint)*edge[...,None])[k==cell]
        base[k==cell,3]=(mask*155)[k==cell]
    mix=np.ones_like(base)*[199,5,243,255]
    mix[(k==5)|(k==6)]=[123,38,255,255]
    mix[(k>=8)&(k<=10)]=[200,7,255,255]
    n=np.ones_like(base)*[128,128,254,255]
    n[:,:,:2]+=np.stack(np.gradient(grain),2)*85
    n[(k>=8)&(k<=10)]=[128,128,255,255]
    for s,t in zip('dnm',[base,n,mix]):
        Image.fromarray(t.clip(0,255).astype('uint8')).save(CACHE/f'Biome_{s}.png')

class Sculpt:
    def __init__(self):
        self.tris=[]
        self.cells=[]
    def lathe(self,x,z,rx,rz,levels,sides=6,angle=0,lean=0):
        a=np.arange(sides)*2*np.pi/sides+angle
        last=None
        for y,r,k in levels:
            irregular=k in (0,1,2,3) and V!=3 and sides>=5
            spread=1+.125*np.cos(3*a+x+z) if irregular else 1
            rise=y+(.11*min(rx,rz)*np.sin(a*2+z)*r if irregular and y>.25 else np.zeros(sides))
            ring=np.stack([x+rx*r*spread*np.cos(a)+lean*y,rise,z+rz*r*spread*np.sin(a)],1)
            if last is not None:
                for j in range(sides):
                    if prev:self.tris.append([last[j-1],ring[j-1],last[j]]);self.cells.append(k)
                    if r:self.tris.append([last[j],ring[j-1],ring[j]]);self.cells.append(k)
            last,prev=ring,r
    def ao(self,x,z,a,b,h=.026,cell=8):
        self.lathe(x,z,a,b,[(h,1,cell),(h,0,cell)],10)
    def crystal(self,x,z,r,h,y=0,lean=.12,k=6):
        self.lathe(x,z,r,r*.82,[(y,1,k),(y+h*.76,.83,k),(y+h,0,7)],5 if V!=3 else 4,.3,lean)
    def slab(self,x,z,a,b,y,h,k,s=6,angle=.3):
        self.lathe(x,z,a,b,[(y,1,k),(y+h*.85,.95,k),(y+h,.83,k if k else 1),(y+h,0,k)],s,angle)
    def roots(self,x,z,r,h):
        for a in np.arange(5)*1.2566:
            dx,dz=np.cos(a),np.sin(a)
            for t in (.36,.75):
                self.lathe(x+r*t*dx,z+r*t*dz,.21*r,.18*r,[(.018,1,4),(h*(1-t)*.65,.66,4),(h*(1-t)*.92,0,5)],5,a,-dx*.4)
    def rock(self,x,z,a,b,h,seed):
        angle=seed*1.71
        self.ao(x,z,a*1.105,b*1.105,.022+seed%17*.0006)
        if V==1:
            self.slab(x,z,a,b,-.15,h+.15,0,5+seed%3,angle)
            for i in range(3 if seed%3==0 else 1):
                self.crystal(x+a*(.46-.23*i),z+b*(.27+.19*i),min(a,b)*(.285-.042*i),h*(1.54-.23*i),-.04,.14-i*.12,2 if i==0 else 6)
        elif V==2:
            for i in range(2):
                self.slab(x+a*i*.055,z,a*(1-i*.09),b*(1-i*.08),i*h*.47-.09,.55*h+.09,0,5,angle+i*.17)
            self.lathe(x,z+b*.24,a*.97,b*.88,[(-.05,1,3),(h*.26,.92,3),(h*.29,0,3)],5,angle)
            self.lathe(x-a*.62,z+b*.53,.15*a,.17*b,[(.015,1.25,4),(h*.51,.69,4),(h*1.04,.42,4),(h*1.06,0,4)],4,angle,.28)
        else:
            for i in range(3):
                self.slab(x,z,a*(1.23-.14*i),b*(1.23-.14*i),h*.33*i-.055,h*.34+.055,0 if i!=1 else 1,4,.78+.09*np.sin(angle))
            if seed%3==1:self.slab(x,z,a*.97,b*.97,h*.976,.044,5,4,.78)
        if seed%4==0 and a>1.3:
            for i in range(3):
                self.slab(x+a*(i-1)*.48,z+b*(.87+.13*np.cos(seed+i)),.18*a,.14*b,-.04,.09+h*.056,1 if V!=2 else 2,4 if V==3 else 5,angle)
    def crown(self,x,z,a,b,y,h):
        if V==3:
            for i in range(3):
                self.lathe(x,z,a*(.84-.18*i),b*(.84-.18*i),[(y+i*h*.41,0,2),(y+i*h*.41,1,2),(y+h*(.92+i*.38),0,3)],7,.31*i)
        else:
            for i in range(V):
                f=1-i*.35
                self.lathe(x+i*a*.39,z,a*f,b*f,[(y+i*h*.46,0,2),(y+h*(.17+i*.46),1,2),(y+h*(.24+i*.46),.96,6 if V==1 else 3),(y+h*(.79+i*.46),.66,2+i),(y+h*(1+i*.46),0,3)],10)
            if V==2:
                for j in range(3):
                    self.lathe(x+a*(j-1)*.58,z+b*.7,.037,.037,[(max(.03,y-.6+j*.11),.35,3),(y+h*.33,1,2)],4)
    def finish(self):
        p=np.array(self.tris,dtype='f')
        k=np.array(self.cells)
        def unit(x):return x/np.maximum(np.linalg.norm(x,axis=-1,keepdims=True),1e-10)
        t=unit(p[:,1]-p[:,0])
        n=unit(np.cross(t,p[:,2]-p[:,0]))
        b=np.cross(n,t)
        v=np.zeros(p.size//3,'3f,4u1,2f')
        v['f0']=p.reshape(-1,3)
        v['f1'][:,:3]=np.repeat(np.rint(n*127+127.5),3,0)
        uv=np.tile([[.12,.11],[.87,.21],[.45,.88]],(len(k),1,1))
        # Each shadow fan uses its own planar projection.
        ids=np.where((k>=8)&(k<=10))[0].reshape(-1,10)
        for group in ids:
            q=p[group][:,:,[0,2]]
            uv[group]=.5+.49*(q-q[:,1:2])/np.maximum(abs(q-q[:,1:2]).max((0,1)),.0001)
        v['f2']=((uv+np.stack([k%4,k//4],1)[:,None,:])/4).reshape(-1,2)
        basis=np.full((len(k),8),32766,dtype='<i2')
        basis[:,:3]=np.rint(t*32766)
        basis[:,4:7]=np.rint(b*32766)
        return v,np.repeat(basis,3,0)

def bake(c,selector=None,sculpt=Sculpt):
    global V
    original=V
    # Operate in world space before copying into the four existing visibility carriers.
    from collections import defaultdict
    anchors={(c.materials['Local'+str(mid)],x,z,w):'Local'+str(mid) for mid,x,z,w,_ in c.anchors}
    buckets=defaultdict(list)
    for material,parts in [('Rim',c.outer),('Crags',c.pieces('Crags')),('Veil',c.pieces('Veil'))]:
        for seed,(v,basis) in enumerate(parts):
            p=v['f0']
            lo,hi=p.min(0),p.max(0)
            center=(lo+hi)/2
            x,y,z=center
            a,h,b=(hi-lo)/[2,1,2]
            kind=0 if material=='Crags' else 1 if material=='Veil' else int(v['f2'][0,0]*2)+2*int(v['f2'][0,1]*2)
            if selector: V=selector(x,z)
            m=sculpt()
            if kind==0 and min(a,b)>.68 and hi[1]>.60:
                m.rock(x,z,a,b,max(.44,hi[1]),seed)
            elif kind==1 and min(a,b)>.34 and (material=='Rim' or lo[1]>.07):
                bottom=max(.18,hi[1]*.52) if material=='Rim' else lo[1]
                if material=='Rim':
                    m.lathe(x,z,.15*a,.15*b,[(-.1,1.8,4),(bottom+.16,1,4)],6)
                m.crown(x,z,a,b,bottom,max(.23,hi[1]-bottom))
            else:
                # Small stones, stems and grasses retain the original silhouette.
                v=v.copy()
                k=[1,4,2,6][kind]
                v['f2']=(v['f2']*.77+.11+[k%4,k//4])/4
            if m.tris:v,basis=m.finish()
            if selector:
                yield (V,material,kind,seed),(v,basis)
                continue
            if material=='Veil':
                x,z=c.caps[np.argmin(np.sum(((c.caps-center)*[1,.55,1])**2,axis=1))][[0,2]]
            i,j=np.floor(np.array([x,z])/18).astype(int)
            w=1+(i*5+j)%6 if material=='Veil' else 0
            for s in (i,i+1):
                for t in (j,j+1):
                    dx,dz=[max(-5600,min(5600,k*1800)) for k in (s,t)]
                    name=anchors[material,dx,dz,w]
                    local=v.copy()
                    local['f0']-=[dx/100,0,dz/100]
                    buckets[name].append((local,basis))
    V=original
    if selector:return
    for name,parts in buckets.items():
        yield name,tuple(np.concatenate(e) for e in zip(*parts))
    for name in ['AmberrootField','Vein','Spent','Hearth']:
        m=Sculpt()
        if name=='Hearth':
            for x,z in [(-5.80,3.15),(.45,3.55)]:
                m.ao(x,z,1.29,1.09,cell=9)
                for i in range(2):
                    m.slab(x,z,1.23-.21*i,1.05-.15*i,.012+.16*i,.18,1 if i==0 else 0,14 if V==3 else 8)
                for i in range(3):
                    m.slab(x,z-.85-.17*i,1.03,.52,.01,.27-.08*i,1,4,.785)
                for i in (-1,1):
                    xx=x+i*.71
                    for y,r,h,k in [(.27,.32,.23,1),(.48,.22,1.13+.29*i,0),(1.6+.29*i,.31,.13,5 if V==3 else 2)]:
                        m.slab(xx,z+.42,r,r,y,h,k,4,.785)
                    if V==1:m.crystal(xx,z+.42,.14,.53,1.7+.29*i)
                    if V==2:m.roots(xx,z+.42,.47,1.45)
                m.lathe(x,z,.48,.48,[(.30,.65,1),(.65,.52,5),(.91,1,1),(1.02,1,5),(1.02,0,4)],10)
        elif name=='Spent':
            m.slab(0,0,.44,.40,-.04,.22,4,7)
        else:
            m.ao(0,0,.94,.82,.032,9 if name=='AmberrootField' else 10)
            m.slab(0,0,.69,.6,-.08,.35,0 if name=='Vein' else 4,8)
            m.roots(0,0,.75,1.2)
            if name=='Vein':
                for i in [-1,1,0]:
                    m.crystal(i*.31,i*.12,.27,.91+.47*(1-abs(i)),.12,i*.27)
            else:
                m.lathe(0,0,.34,.31,[(.12,1.32,4),(.57,.74,4),(.96,.93,4),(1.05,.82,5),(1.05,0,7)],8)
                for i in (-1,1):
                    m.crystal(.17*i,.04,.15,.69,.46,.35*i,5)
                    m.slab(.46*i,.15,.21,.24,.06,.37,2 if V!=3 else 1,4,.78)
                if V==2:m.crown(.13,.03,.38,.33,.93,.23)
                if V==1:m.crystal(.05,.23,.12,.58,.56)
        yield name,m.finish()

def install(c,models):
    models.update({134293116:'Vein',134293117:'Spent'})
    models_path=CACHE/'models.json'
    assert models_path.is_file(),'run biome.py before building'
    for name in json.loads(models_path.read_bytes()):
        c.meshes[name]=(CACHE/(name+'.mesh')).read_bytes()
        c.materials[name]='Biome'
    original=c.texture
    @lru_cache(None)
    def tex(source,s):
        return Image.open(CACHE/f'{source}_{s}.png').convert('RGBA')
    def texture(name,s):
        mat=c.materials.get(name,name)
        if mat in ('Biome','AbyssBasalt','Shelf'):return tex(mat,s)
        im=original(name,s)
        if s=='d' and mat in ('Fronds','Dew'):
            a=np.array(im)
            a[:,:,:3]=np.clip(a[:,:,:3]*[[.97,.93,1.03],[.97,1.08,.61],[.85,.86,.94]][V-1],0,255)
            return Image.fromarray(a)
        return im
    c.texture=texture

if __name__=='__main__':
    assert V and __debug__
    import field_chunks as c
    CACHE.mkdir(parents=True,exist_ok=True)
    OUT.mkdir(parents=True,exist_ok=True)
    ground()
    atlas()
    counts={}
    for name,(v,b) in bake(c):
        c.meshes.pop(name,None)
        print(name,len(v)) if len(v)>50000 else None
        c.pack(name,'Biome',v,b)
        counts[name]=len(v)//3
        (CACHE/(name+'.mesh')).write_bytes(c.meshes[name])
    (CACHE/'models.json').write_text(json.dumps(counts))
    print(len(counts),sum(counts.values()))
