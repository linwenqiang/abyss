"""Bake continuous world-space PBR and spatially batched, collision-independent scenery."""
import json,os,sys
from pathlib import Path
from collections import defaultdict
from functools import lru_cache
import numpy as np
import cv2 as cv
from PIL import Image
import biome as bio
here=Path(__file__).resolve().parent
cache=here/'private/fusion'
report=here.parents[1]/'outputs/V0.20/验真/10001'
def zone(x,y):
    if x>15.9+1.25*np.sin(y/5.4):return 3
    if y< -9.6+1.1*np.sin(x/4.1) and x> -18.2+1.45*np.cos(y/6):return 2
    return 1

def smooth(x):
    v=np.clip(x,0,1)
    return v*v*(3-2*v)

def fields(x,y):
    temple=smooth(.5+(x-15.9-1.25*np.sin(y/5.4))/10)
    grove=smooth(.5+(-9.6+1.1*np.sin(x/4.1)-y)/10)*smooth(.5+(x+18.2-1.45*np.cos(y/6))/10)
    return (1-grove)*(1-temple),grove*(1-temple),temple

def terrain():
    # 32 pixels of real neighbour data on each side. 960 texels cover 30 metres.
    q=(np.arange(1024,dtype='f')-511.5)/32
    yy,xx=np.meshgrid(-q,q,indexing='ij')
    src=lambda d,s:np.array(Image.open(d).convert('RGB'))
    def sample(a,x,y):
        return cv.remap(a,x,y,cv.INTER_LINEAR,borderMode=cv.BORDER_WRAP).astype('f')
    outer={s:[sample(src(here/f'private/biome{i}/Shelf_{s}.png',s),(xx%30)*(1024/30)-.5,((-yy)%30)*(1024/30)-.5) for i in (1,2,3)] for s in 'dnm'}
    center={s:src(here/f'field/AbyssBasalt_{s}.png',s) for s in 'dnm'}
    old=sample(src(here/'field/Shelf_d.png','d'),(xx%30)*(1024/30)-.5,((-yy)%30)*(1024/30)-.5)
    prev={}
    seams=[]
    bands=[]
    edge=[]
    preview=Image.new('RGB',(2400,2400))
    for ix in range(-2,3):
        for iy in range(-2,3):
            x,y=xx+30*ix,yy+30*iy
            a,b,c=fields(x,y)
            r=np.maximum(abs(x),abs(y))
            fade=smooth((r-20)/8)[...,None]
            inner=smooth((r-6)/12)[...,None]
            for s in 'dnm':
                f,g,h=outer[s]
                tile=f*a[...,None]+g*b[...,None]+h*c[...,None]
                if abs(ix)<=1 and abs(iy)<=1:
                    basin=sample(center[s],(x+30)*(2048/60)-.5,(30-y)*(2048/60)-.5)
                    if s=='d':
                        # Preserve local contact and lamp pools while tinting the inner transition.
                        basin+=inner*(tile-f)*.82
                    else:
                        basin+=inner*(tile-f)*.55
                    tile=basin*(1-fade)+tile*fade
                rgb=np.rint(tile).clip(0,255).astype('u1')
                image=Image.fromarray(rgb)
                image.save(cache/f'Plate{(ix+2)*5+iy+2}_{s}.png',compress_level=1)
                if s!='d':continue
                preview.paste(image.crop((32,32,992,992)).resize((480,480)),((ix+2)*480,(2-iy)*480))
                l=rgb@np.array([.2126,.7152,.0722],'f')
                for other,left,right in [((ix-1,iy),l[:,32],l[:,31]),((ix,iy-1),l[991],l[992])]:
                    if other not in prev:continue
                    before=prev[other][0 if other[0]!=ix else 1]
                    assert np.max(abs(before-right))<.01,(ix,iy,other,np.max(abs(before-right)))
                    seams.append(float(np.abs(left-before).mean()))
                prev[ix,iy]=(l[:,991].copy(),l[32].copy())
                for k,w in enumerate((b,c)):
                    for axis in (0,1):
                        u,v=np.diff(l,axis=axis),np.diff(w,axis=axis)
                        mask=(abs(v)>1e-5)&(abs(v)<.05)
                        if mask.sum()>1000:bands.append(float(np.abs(u[mask]).mean()))
                for axis in (0,1):
                    mask=(np.diff(r>=28,axis=axis))
                    if mask.any():edge.append(float(abs(np.diff(l,axis=axis)[mask]).mean()))
    metrics=dict(plate=seams,blend=bands,basin=edge)
    (report/'seams.json').write_text(json.dumps(metrics,indent=2))
    print('seams',[(k,len(v),max(v)) for k,v in metrics.items()],flush=True)
    preview.save(report/'world.jpg',quality=95)
    assert max(seams+bands+edge)<3

def plate(c,i):
    v,b=c.read('Shelf')
    v,b=v[:6],b[:6]
    v['f0'][:,0]=v['f2'][:,0]*30-15
    v['f0'][:,2]=15-v['f2'][:,1]*30
    v['f2']=(v['f2']*960+32)/1024
    # Extend outermost coordinates beyond the far corners of the free camera.
    # Mirror the last 9m across the rim, keeping edge UV and carrier unchanged.
    v['f0'][:,1]=.012
    parts=[(v,b)]
    for axis,d in [(0,i//5-2),(2,i%5-2)]:
        if abs(d)!=2:continue
        for a,base in list(parts):
            face=a[[0,2,1,3,5,4]].copy()
            coord=face['f0'][:,axis]
            t=(15-coord*np.sign(d))/30
            coord[:]=np.sign(d)*(15+9*t)
            ch=0 if axis==0 else 1
            border=.5+np.sign(d)*(1 if ch==0 else -1)*480/1024
            face['f2'][:,ch]=border+(face['f2'][:,ch]-border)*.3
            parts.append((face,base[[0,2,1,3,5,4]]))
    name='GroundPlate'+str(i)
    c.pack(name,'Plate',*(np.concatenate(x) for x in zip(*parts)))
    return c.meshes[name]

def atlas():
    for s in 'dnm':
        sheet=Image.new('RGBA',(512,512))
        for z in (1,2,3):
            a=np.array(Image.open(here/f'private/biome{z}/Biome_{s}.png').convert('RGBA'))
            if s=='d':
                # Ore and wood contact fans occupy atlas cells 10 and 9 respectively.
                for col,mul in [(1,[.46,.33,.30][z-1]),(2,[.23,.32,.31][z-1])]:
                    cell=a[256:384,128*col:128*col+128,:3]
                    y,x=np.mgrid[-64:64,-64:64]
                    # Opaque native material: feather to the local ground colour
                    # before the polygon rim, independent of shader alpha handling.
                    radius=np.hypot(x,y/0.87)
                    weight=smooth((55-radius)/12)
                    rim=np.array([[25,42,59],[24,44,46],[25,31,43]][z-1])
                    base=cell*mul
                    cell[:]=np.rint(base*weight[...,None]+rim*(1-weight[...,None]))
                if z==3:
                    # Worn gilt should read as a bevel, not a glowing roof.
                    a[128:256,128:256,:3]=(a[128:256,128:256,:3]*.74).astype('u1')
            sheet.paste(Image.fromarray(a).resize((256,256)),(((z-1)%2)*256,((z-1)//2)*256))
        sheet.paste(Image.open(here/f'field/Fronds_{s}.png').resize((256,256)),(256,256))
        sheet.save(cache/f'Fusion_{s}.png')

def uv(v,z):
    v=v.copy()
    v['f2']=(np.clip(v['f2'],.003,.997)+[(z-1)%2,(z-1)//2])*.5
    return v

def props(c,level):
    # The old field copied every piece to four carriers. Group whole meshes once,
    # using smaller sectors and one common atlas so moss, props and shards co-batch.
    groups=defaultdict(list)
    totals=defaultdict(int)
    def add(v,b,z):
        p=v['f0']
        x,_,y=(p.min(0)+p.max(0))/2
        key=tuple(int(np.clip(np.floor(a/16)*16+8,-54,54)) for a in (x,y))
        local=uv(v,z)
        local['f0']-=[key[0],0,key[1]]
        groups[key].append((local,b))
        totals[z]+=len(v)//3
    # Top-down static canopy LOD. Never change the source studies or resource units.
    class Canopy(bio.Sculpt):
        def lathe(self,x,z,rx,rz,levels,sides=6,angle=0,lean=0):
            if level>=7 and len(levels)>=3 and levels[0][1]==0 and levels[0][2]==2:
                levels=levels[1:]
                sides=max(5,sides-(4 if level>=9 else 3))
            if level>=8 and len(levels)==4 and levels[0][0]<0 and levels[0][2] in (0,1) and rx<1:
                # One profile edge instead of two on foot chips only.
                levels=[levels[0],levels[2],levels[3]]
                sides=min(sides,5)
            super().lathe(x,z,rx,rz,levels,sides,angle,lean)
    for (z,mat,kind,seed),(v,b) in bio.bake(c,zone,Canopy):
        p=v['f0']
        if p[:,1].max()<.016:continue
        if kind==0 and p[:,1].max()<(.07+.045*level) and seed%(level+2)!=0:continue
        if kind in (2,3) and seed%(2+level):continue
        if level>=1 and kind==0 and len(v)>100:
            # Remove fully buried and downward internal surfaces, never a contact fan.
            pts=p.reshape(-1,3,3)
            nor=v['f1'].reshape(-1,3,4)[:,0,1]
            keep=(pts[:,:,1].max(1)>.014)&(nor>8)
            if level>=2:
                # Distant retaining walls need their silhouette, not sub-pixel foot chips.
                keep &= (pts[:,:,1].max(1)>.15)|(pts[:,:,1].min(1)>.014)
            if level>=5:
                # Cut downward bevels and tiny internal slivers from the upper view.
                cross=np.cross(pts[:,1]-pts[:,0],pts[:,2]-pts[:,0])
                keep &= (nor>=65)&(np.linalg.norm(cross,axis=1)>.004*(level-4))
            v,b=v[np.repeat(keep,3)],b[np.repeat(keep,3)]
        if len(v):add(v,b,z)
    for j,(v,b) in enumerate(c.pieces('Fronds')):
        if j%(level+2)==0:add(v,b,4)
    # A two-tier ruin on the existing impassable eastern ridge. The two flanking
    # pillars and gold edge are in the same sector and draw as the cliff.
    for x,z in [(52.7,5.8),(51.7,-27.4)]:
        m=bio.Sculpt()
        m.ao(x,z,3.4,3.4)
        for j,r in enumerate([3.15,2.56]):
            m.slab(x,z,r,r,j*.63,.66,1,14)
            m.slab(x,z,r*.94,r*.94,j*.63+.6,.09,5,14)
            m.slab(x,z,r*.86,r*.86,j*.63+.67,.07,0,14)
        for j in (-1,1):
            xx=x+j*1.54
            m.slab(xx,z+.9,.72,.72,1.33,2.78+.4*j,0,4,.785)
            m.slab(xx,z+.9,.85,.85,4.08+.4*j,.18,5,4,.785)
        add(*m.finish(),3)
    layout=[]
    for (x,y),parts in sorted(groups.items()):
        batch=[]
        def emit():
            v,b=(np.concatenate(g) for g in zip(*batch))
            mid=134297000+len(layout)
            c.pack(f'Sector{mid}','Fusion',v,b)
            (cache/f'Sector{mid}.mesh').write_bytes(c.meshes[f'Sector{mid}'])
            layout.append([mid,100*x,100*y])
        size=0
        for part in parts:
            if size+len(part[0])>65000:
                emit()
                batch=[]
                size=0
            size+=len(part[0])
            batch.append(part)
        if size:emit()
    (here/'src/fusion_layout.lua').write_text('-- Generated by fusion_assets.py. Coordinates in cm.\nreturn {\n'+''.join('    {%d,%d,%d},\n'%tuple(r) for r in layout)+'}\n','utf8')
    result=dict(level=level,sectors=len(layout),triangles=sum(totals.values()),byAtlas=dict(totals))
    (cache/'layout.json').write_text(json.dumps(layout))
    (report/f'assets-{level}.json').write_text(json.dumps(result,indent=2))
    print(result,flush=True)
    for name,z,source in [('AmberrootField',1,'AmberrootField'),('Hearth',1,'Hearth'),('Spent',1,'Spent'),('MossTree',2,'AmberrootField'),('TempleTree',3,'AmberrootField')]+[(f'Vein{i}',i,'Vein') for i in (1,2,3)]:
        data=(here/f'private/biome{z}/{source}.mesh').read_bytes()
        n=len(data)//42
        v=np.frombuffer(data,'3f,4u1,2f',n,n*2)
        if source in ('AmberrootField','Vein'):
            # Leave a visible annulus under the root crown. AO normals/UVs
            # belong to the same mesh, and are removed on depletion.
            v=v.copy()
            patch=v['f2'][:,1]>.5
            for axis in (0,2):
                v['f0'][:,axis]*=np.where(patch,1.12,.81 if source=='AmberrootField' else .95)
            v['f2'][patch]=((v['f2'][patch]*4%1-.5)*.89+.5+[1 if source=='AmberrootField' else 2,2])/4
        (cache/f'{name}.mesh').write_bytes(data[:2*n]+uv(v,z).tobytes()+data[n*26:])

def install(c,models):
    for key in list(models):
        if key==134293128 or 134294000<=key<=134295003:del models[key]
    models.update({134293116:'Vein1',134293117:'Vein2',134293118:'Vein3',134293119:'MossTree',134293120:'TempleTree',134293121:'Spent'})
    layout=json.loads((cache/'layout.json').read_bytes())
    models.update({mid:f'Sector{mid}' for mid,_,_ in layout})
    for mid,n in models.items():
        if n.startswith('Sector') or mid in (134293102,134293108) or 134293116<=mid<=134293121:
            c.meshes[n]=(cache/f'{n}.mesh').read_bytes()
            c.materials[n]='Fusion'
    ground(c,models)

def ground(c,models):
    for i in range(25):
        name=f'Plate{i}'
        models[134296000+i]=name
        c.meshes[name]=plate(c,i)
    # A 60m native fallback at 6mm, below the detail sheet at 12mm.
    # Adjacent fallbacks sample the same eight-texel/metre world map.
    v,b=c.read('Shelf')
    v,b=v[:6],b[:6]
    v['f0'][:,0]=v['f2'][:,0]*60-30
    v['f0'][:,2]=30-v['f2'][:,1]*60
    v['f2']=(v['f2']*480+16)/512
    # The central area has a full-resolution plate on exactly the same
    # anchor. Keep a small guard overlap, skip the hidden inner 29x29m.
    parts=[]
    for x0,x1,z0,z1 in [(-30,-14.5,-30,30),(14.5,30,-30,30),(-14.5,14.5,-30,-14.5),(-14.5,14.5,14.5,30)]:
        q=v.copy()
        for axis,lo,hi in [(0,x0,x1),(2,z0,z1)]:
            q['f0'][:,axis]=np.where(v['f0'][:,axis]>0,hi,lo)
        q['f2'][:,0]=.5+q['f0'][:,0]/64
        q['f2'][:,1]=.5-q['f0'][:,2]/64
        parts.append(q)
    v,b=np.concatenate(parts),np.tile(b,(4,1))
    for i in range(25):
        name=f'Distant{i}'
        models[134296100+i]=name
        c.pack(name,'Distant',v,b)
    @lru_cache(None)
    def world(s):
        full=Image.new('RGBA',(1200,1200))
        for i in range(25):
            with Image.open(cache/f'Plate{i}_{s}.png') as tile:
                core=tile.crop((32,32,992,992)).resize((240,240),Image.Resampling.BOX)
                full.paste(core,(240*(i//5),240*(4-i%5)))
        return Image.fromarray(np.pad(np.asarray(full),((136,136),(136,136),(0,0)),mode='symmetric'))
    old=c.texture
    @lru_cache(None)
    def atlas_image(s):return Image.open(cache/f'Fusion_{s}.png').convert('RGBA')
    def texture(name,s):
        if name.startswith('Plate'):return Image.open(cache/f'{name}_{s}.png').convert('RGBA')
        if name.startswith('Distant'):
            i=int(name[7:])
            x,y=i//5*240,(4-i%5)*240
            return world(s).crop((x,y,x+512,y+512))
        if c.materials.get(name)=='Fusion':return atlas_image(s)
        return old(name,s)
    c.texture=texture

if __name__=='__main__':
    import field_chunks as chunks
    cache.mkdir(parents=True,exist_ok=True)
    report.mkdir(parents=True,exist_ok=True)
    for i in (1,2,3):
        base=here/f'private/biome{i}'
        if not (base/'models.json').is_file():
            import subprocess
            subprocess.run([sys.executable,'-B',here/'biome.py'],env={**os.environ,'ABYSS_BIOME':str(i)},check=True)
    if '--terrain' in sys.argv:terrain()
    atlas()
    props(chunks,int(sys.argv[1]))
