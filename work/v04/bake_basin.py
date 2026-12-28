"""Bake wet slate, cast shadows and ambient occlusion in map coordinates after pack_grotto.py."""
from pathlib import Path
import cv2 as cv
import numpy as np
from PIL import Image

field=Path(__file__).resolve().parent/'field'
N=2048
span=60
ppm=N/span
rng=np.random.default_rng(92)
vertex=np.dtype([('pos','<3f'),('normal','4u1'),('uv','<2f')])

def plane():
    # A unique apron surrounds the original 1664-square central island.
    edges=(-80,-24.375,24.375,80)
    points=[]
    for a,b in zip(edges,edges[1:]):
        for c,d in zip(edges,edges[1:]):
            points.extend(((a,c),(b,c),(b,d),(a,c),(b,d),(a,d)))
    stream=np.empty(len(points),dtype=vertex)
    x,z=np.array(points).T
    stream['pos']=np.c_[x,np.full(len(x),.012),-z]
    stream['normal']=[128,255,128,0]
    xy=np.array(points)
    stream['uv']=np.interp(xy,edges,[0,192/N,1-192/N,1])
    tangent=np.tile(np.array([1,0,0,1,0,0,-1,1],'<i2')*32766,(len(x),1))
    ix=np.arange(len(x),dtype='<u2').reshape(-1,3)[:,[0,2,1]]
    (field/'AbyssBasalt.mesh').write_bytes(ix.tobytes()+stream.tobytes()+tangent.tobytes())

def shadow(name):
    data=(field/(name+'.mesh')).read_bytes()
    count=len(data)//42
    x,h,z=np.frombuffer(data,vertex,count,2*count)['pos'].T
    # Native Z grows down-screen. Mesh V grows toward the north.
    def project(shift):
        mask=np.zeros((N,N),np.uint8)
        points=np.rint(np.c_[x+shift*h,-z-shift*h*.53]*ppm+N/2).astype('i4')
        for tri in points.reshape(-1,3,2):
            cv.fillConvexPoly(mask,tri,255)
        return mask.astype('f')/255
    footprint=project(0)
    return blur(footprint,3),blur(footprint,23),blur(project(.32),8)

def blur(x,s):
    if s<10:return cv.GaussianBlur(x,(0,0),s)
    return cv.resize(cv.GaussianBlur(cv.resize(x,(512,512),interpolation=cv.INTER_AREA),(0,0),s/4),(N,N))

def noise(k):
    return cv.resize(rng.standard_normal((k,k),dtype='f'),(N,N),interpolation=cv.INTER_CUBIC)

def save(slot,pixels):
    # Across the rim, sample clean slate in world space, never mirrored prop shadows.
    # One continuous UV per vertex, one-to-one world density at the centre.
    axis=np.interp(np.arange(N)+.5,[0,192,N-192,N],[-80,-24.375,24.375,80]).astype('f')
    xx,zz=np.meshgrid(axis,axis)
    fade=np.clip((np.maximum(abs(xx),abs(zz))-24.375)/5,0,1)[...,None]
    clean=raw_tone[...,None]*np.array([10,41,60],'f') if slot=='d' else pixels
    remote=cv.remap(blur(clean,1.3),(xx+80)*(N/160)-.5,(zz+80)*(N/160)-.5,cv.INTER_LINEAR,borderMode=cv.BORDER_REPLICATE)
    local=cv.remap(pixels,xx*ppm+N/2-.5,zz*ppm+N/2-.5,cv.INTER_LINEAR,borderMode=cv.BORDER_REPLICATE)
    # Fade to unpatterned wet rock before the low-density outer apron.
    edge=np.clip((np.maximum(abs(xx),abs(zz))-23)/3,0,1)[...,None]
    slate=np.array(dict(d=[10,41,60],n=[128,128,255],m=[191,8,255])[slot],'f')
    pixels=(local*(1-fade)+remote*fade)*(1-edge)+slate*edge
    pixels[:2]=pixels[-2:]=pixels[:,:2]=pixels[:,-2:]=dict(d=[10,41,60],n=[128,128,255],m=[191,8,255])[slot]
    Image.fromarray(np.clip(pixels,0,255).astype('u1')).save(field/('AbyssBasalt_'+slot+'.png'))

plane()
j,i=np.indices((N,N),dtype='f')
x,y=(i+.5-N/2)/ppm,-(j+.5-N/2)/ppm
# Jittered slate joints with a thin chipped shoulder. Only one set of plates over the arena.
sub=cv.Subdiv2D((0,0,N,N))
for a in range(20,N,42):
    for b in range(20,N,42):
        sub.insert(tuple(np.clip([a,b]+rng.uniform(-17,17,2),1,N-1)))
values=np.zeros((N,N),dtype='f')
lines=np.ones_like(values,dtype='u1')
for poly in sub.getVoronoiFacetList([])[0]:
    pts=np.rint(poly).astype('i4')
    cv.fillConvexPoly(values,pts,rng.normal())
    cv.polylines(lines,[pts],True,0)
def warp():
    return 4*noise(54)+1.35*noise(190)+.48*noise(540)+.15*noise(N)
u,v=i+warp(),j+warp()
def sample(mat):
    return cv.remap(mat,u,v,cv.INTER_LINEAR,borderMode=cv.BORDER_REFLECT)
dist=sample(cv.distanceTransform(lines,cv.DIST_L2,5))
seam=np.exp(-dist*1.52)
bevel=np.exp(-dist*.45)
grain=noise(140)*.46+noise(320)*.31+noise(675)*.19+noise(N)*.12
tone=1+sample(values)*.061+grain*.114+noise(31)*.04-seam*.32-bevel*.08
raw_tone=tone.copy()
height=.47*grain+noise(57)*.71-bevel*2.35-seam*.46
gy,gx=np.gradient(blur(height,.62))
save('n',np.dstack([128-42*gx,128+42*gy,np.sqrt(np.maximum(0,1-(gx**2+gy**2)*.109))*127+128]))
save('m',np.dstack([191+grain*14+bevel*40,8+grain*2,255-seam*48]))
r=((x+2.6)/12)**2+((y-1.05)/10)**2
core=np.exp(-r*.71)
pool=np.exp(-((x+1.7)/8)**2-((y+4)/7.6)**2)
rgb=np.array([11,51,70],'f')+core[...,None]*np.array([60,44,50],'f')+pool[...,None]*np.array([9,33,30],'f')
for a,b in [(-5.8,3.15),(.45,3.55)]:
    glow=np.exp(-((x-a)**2+(y-b+.52)**2)/24)
    rgb+=glow[...,None]*np.array([11,-16,-17],'f')
for name,depth in [('Veil',.78),('Fronds',.65),('Crags',.92),('Hearth',.87)]:
    near,far,cast=shadow(name)
    if name=='Veil':
        rgb+=far[...,None]*np.array([0,83,97],'f')
    tone*=1-depth*(near*.41+far*.32+cast*.27)
# Scatter ember slivers in stone fissures close to the two hearths.
surface=rgb*tone[...,None]
for _ in range(420):
    a,b=rng.normal([-2.6,2.8],[4.3,3.4])
    u,v=round(N/2+a*ppm),round(N/2-b*ppm)
    if dist[v,u]>6:continue
    length=rng.uniform(1.2,4.7)
    angle=rng.uniform(-3.14,3.14)
    du,dv=np.rint([np.sin(angle)*length,np.cos(angle)*length]).astype(int)
    cv.line(surface,(u+1,v+1),(u+du+1,v+dv+1),(28,39,51),1)
    cv.line(surface,(u,v),(u+du,v+dv),tuple(rng.choice([[108.,75.,41.],[77.,68.,53.],[128.,91.,62.]])),1)
save('d',surface)
