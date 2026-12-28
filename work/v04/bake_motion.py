"""Compile small solid flame tongues, ember clusters and two layers of motes for Y3."""
import json
from pathlib import Path
import numpy as np
from PIL import Image

field=Path(__file__).resolve().parent/'field'
rng=np.random.default_rng(9304)
counts={}
tri=[]
def shell(rings,sides=6):
    # Rings are in local ground X/Z, Y up. V indexes the palette strip.
    a=np.arange(sides)*np.pi*2/sides
    prev=None
    for x,z,y,r,t in rings:
        row=np.c_[x+r*np.cos(a),y+0*a,z+r*np.sin(a),t+0*a]
        if prev is not None:
            for j in range(sides):
                for face in ((prev[j-1],row[j-1],prev[j]),(row[j-1],row[j],prev[j])):
                    tri.append(face)
        prev=row

def seed(x,z,y,r,h):
    shell([(x,z,y-h,.001,.26),(x,z,y,r,.95),(x,z,y+h,.001,.58)],4)

def emit(name,colors):
    a=np.array(tri)
    normal=np.cross(a[:,1,:3]-a[:,0,:3],a[:,2,:3]-a[:,0,:3])
    def unit(v):return v/np.maximum(np.linalg.norm(v,axis=1,keepdims=True),1e-9)
    n=np.repeat(unit(normal),3,axis=0)
    n[np.linalg.norm(n,axis=1)<.5]=[0,1,0]
    t=unit(np.cross(n,np.where((np.abs(n[:,0])>.88)[:,None],[0,1,0],[1,0,0])))
    b=np.cross(n,t)
    v=np.empty(len(n),dtype=[('p','3f'),('n','4u1'),('uv','2f')])
    v['p']=a[:,:,:3].reshape(-1,3)
    v['n'][:,:3]=np.rint(127.5+n*127.49)
    v['n'][:,3]=0
    v['uv']=np.c_[a[:,:,3].ravel(),np.full(len(n),.5)]
    dirs=np.rint(np.c_[t,np.ones(len(n)),b,np.ones(len(n))]*32766).astype('<i2')
    ix=np.arange(len(n),dtype='<u2').reshape(-1,3)[:,[0,2,1]]
    (field/(name+'.mesh')).write_bytes(ix.tobytes()+v.tobytes()+dirs.tobytes())
    strip=np.stack([np.interp(np.linspace(0,1,256),np.linspace(0,1,len(colors)),ch) for ch in zip(*colors)],1)
    Image.fromarray(np.tile(strip.astype('u1'),(256,1,1))).save(field/(name+'_d.png'))
    for slot,c in [('n',(128,128,255)),('m',(204,0,255))]:
        Image.new('RGB',(256,256),c).save(field/(name+'_'+slot+'.png'))
    counts[name]=len(tri)
    tri.clear()

for x,z,h,r in [(0,0,1.23,.245),(.19,.04,.77,.133),(-.17,.06,.64,.115),(.02,-.15,.82,.12)]:
    shell([(x,z,0,.02,.65),(x,z,.18,r,.98),(x-.04,z,h*.42,r*.75,.78),
           (x+.09,z+.035,h*.69,r*.45,.42),(x+.02,z+.09,h,.006,.07)],8)
emit('Wick',[(236,64,6),(255,111,13),(255,188,35),(255,254,169)])
for _ in range(5):
    x,z=rng.uniform(-.37,.37,2)
    seed(x,z,rng.uniform(0,.68),rng.uniform(.022,.046),rng.uniform(.044,.091))
emit('Spark',[(255,103,15),(255,235,114)])
for name in ('MistA','MistB'):
    for _ in range(91):
        a=rng.uniform(0,2*np.pi)
        r=rng.uniform(.48,1.23)
        size=rng.uniform(.032,.069)
        seed(np.cos(a)*19*r-2.6,np.sin(a)*12*r+1,rng.uniform(.35,2.6),size,size*1.28)
    emit(name,[(17,95,142),(67,208,252),(224,255,255)] if name=='MistA' else [(50,63,125),(157,156,246),(218,220,255)])
(field/'motion.json').write_text(json.dumps(counts,indent=2)+'\n',encoding='utf8')
print(counts)
