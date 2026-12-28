'''Bake outer clusters from existing PBR components. One static batch per sector.'''
import json
import numpy as np
from PIL import Image
from field_components import components,field

sources=['Crags','Veil','Fronds','Dew']
for slot in 'dnm':
    atlas=Image.new('RGB',(512,512))
    for j,name in enumerate(sources):
        with Image.open(field/f'{name}_{slot}.png') as im:
            atlas.paste(im,((j%2)*256,(j//2)*256))
    atlas.save(field/f'Rim_{slot}.png')

rng=np.random.default_rng(9503)
assets={}
for j,name in enumerate(sources):
    v,part,centers,size,uv=components(name)
    n=len(v)
    data=(field/(name+'.mesh')).read_bytes()
    verts=np.frombuffer(data,'3f,4u1,2f',n,2*n).copy()
    verts['f2']=(np.clip(uv,.004,.996)+[j%2,j//2])*.5
    dirs=np.frombuffer(data,'<i2',8*n,26*n).reshape(n,8)
    assets[name]=(verts,dirs,part,centers,size)
    if name=='Crags':
        rocks=np.where((size[:,1]>1.4)&(size[:,0]>1.5)&(size[:,2]>1.5)&(np.bincount(part)<=22))[0]
    if name=='Veil':
        stems=np.zeros(len(size),bool)
        stems[part[uv.reshape(-1,3,2)[:,0,1]>.85]]=True
        caps=np.where(~stems & (size[:,0]>1.25) & (size[:,0]<3.7)&(np.bincount(part)<=195))[0]
        roots=np.where(stems)[0]

def copy(name,ids,origin,scale,offset,yaw):
    verts,dirs,part,_,_=assets[name]
    use=np.repeat(np.isin(part,ids),3)
    chunk=verts[use].copy()
    c,s=np.cos(yaw),np.sin(yaw)
    rot=np.array([[c,0,s],[0,1,0],[-s,0,c]])
    chunk['f0']=((chunk['f0']-origin)*scale)@rot+offset
    chunk['f1'][:,:3]=np.clip(np.rint((chunk['f1'][:,:3]-127.5)@rot+127.5),0,255)
    basis=dirs[use].copy()
    for start in (0,4):
        vec=basis[:,start:start+3]
        vec[:]=np.rint(vec@rot)
    batches.append((chunk,basis))

def rock(x,z,r):
    _,_,_,centers,size=assets['Crags']
    k=rng.choice(rocks)
    copy('Crags',[k],centers[k],r/max(size[k,0],size[k,2]),[x,.05,z],rng.uniform(0,6.28))

def fungus(x,z,r):
    _,_,_,c,size=assets['Veil']
    k=rng.choice(caps)
    root=roots[np.linalg.norm((c[roots]-c[k])*[1,.3,1],axis=1).argmin()]
    origin=c[root].copy()
    origin[1]-=size[root,1]/2
    scale=r/max(size[k,0],size[k,2])
    angle=rng.uniform(0,6.28)
    copy('Veil',[root,k],origin,scale,[x,-.09,z],angle)
    dew=assets['Dew'][3]
    dots=np.where(np.linalg.norm(dew-c[k],axis=1)<.6*size[k,0])[0][:5]
    if len(dots):copy('Dew',dots,origin,scale,[x,-.09,z],angle)

def leaves(x,z):
    centers=assets['Fronds'][3]
    k=rng.integers(len(centers))
    ids=np.argsort(np.linalg.norm(centers-centers[k],axis=1))[:14]
    origin=centers[k].copy()
    origin[1]=0
    copy('Fronds',ids,origin,rng.uniform(.85,1.5),[x,.015,z],rng.uniform(0,6.28))

counts={}
for ix in (-1,0,1):
    for iz in (-1,0,1):
        if not ix and not iz:continue
        batches=[]
        # The outer ridge occupies the full edge of the playable square. Leave
        # winding low channels between the near outcrops and the distant wall.
        for a,b in [(ix,0),(0,iz)]:
            if not a and not b:continue
            for i in range(16):
                t=-15+1.98*i
                d=12+2*np.sin(t*.38+ix-iz)+rng.uniform(-1.3,1.3)
                if (b and iz==-1):d+=1
                rock(a*d+b*t,b*d+a*t,rng.uniform(4,8))
                rock(a*(d+5)+b*t,b*(d+5)+a*t,rng.uniform(6,10))
        for _ in range(6 if ix and iz else 5):
            x,z=rng.uniform(-12,12,2)
            while max(abs(ix*30+x),abs(iz*30+z))<26:
                x,z=rng.uniform(-12,12,2)
            for j in range(4):
                dx,dz=rng.normal(0,1.65,2)
                rock(x+dx,z+dz,rng.uniform(1.4,3.7))
                leaves(x+dx,z+dz)
            for j in range(2):
                dx,dz=rng.normal(0,1.5,2)
                fungus(x+dx,z+dz,rng.uniform(1.2,3.4))
        verts,basis=[np.concatenate(items) for items in zip(*batches)]
        n=len(verts)
        assert n<65536
        index=np.arange(n,dtype='<u2').reshape(-1,3)[:,[0,2,1]]
        name=f'Rim{len(counts)}'
        counts[name]=n//3
        (field/(name+'.mesh')).write_bytes(index.tobytes()+verts.tobytes()+basis.tobytes())
(field/'rim.json').write_text(json.dumps(counts,indent=2)+'\n')
print(counts,sum(counts.values()))
