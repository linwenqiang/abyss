"""Chiselled, four-buttress foundation. One native mesh, three albedos."""
from functools import lru_cache
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter
from biome import Sculpt

NAMES=('CrystalSocket','SocketReady','SocketDenied')

def geometry():
    m=Sculpt()
    # Profile entries give height, radius and the material of the incoming face.
    def carve(profile, angle=0, offset=0, aspect=1, sides=48, power=1, arc=None):
        a=np.linspace(0,2*np.pi,sides+1) if arc is None else np.linspace(*arc,sides+1)
        x,z=[np.sign(v)*abs(v)**power for v in (np.cos(a),np.sin(a))]
        c,s=np.cos(angle),np.sin(angle)
        for i,(h,r,k) in enumerate(profile):
            u=offset+x*r
            v=z*r*aspect
            ring=np.stack((u*c-v*s,np.full_like(x,h),u*s+v*c),1)
            if i:
                for j in range(sides):
                    if prev:
                        m.tris.append([last[j],ring[j],last[j+1]])
                        m.cells.append(k)
                    if r:
                        m.tris.append([last[j+1],ring[j],ring[j+1]])
                        m.cells.append(k)
            last,prev=ring,r
    m.ao(0,0,.75,.75,.018)
    carve([(0,.60,0),(.036,.658,0),(.098,.658,1),(.145,.612,2),
           (.16,.584,0),(.185,.584,3),(.20,.62,2),(.28,.62,1),
           (.32,.58,2),(.33,.48,1),(.33,0,0)],power=.55)
    for i in range(12):
        a=i*np.pi/6
        carve([(.31,.49,0),(.35,.52,1),(.41,.49,2),(.425,.43,1),
               (.425,.34,2),(.39,.316,3),(.30,.316,0)],a,arc=(-.25,.25),sides=9)
    carve([(.32,.32,0),(.45,.35,0),(.478,.331,3),(.478,.29,4),
           (.454,.268,3),(.366,.268,5),(.362,0,5)],sides=64)
    for i in range(4):
        a=i*np.pi/2
        carve([(.02,.192,0),(.10,.225,1),(.19,.22,2),(.24,.20,0),
               (.42,.164,1),(.49,.155,2),(.515,.152,3),(.59,.15,1),
               (.64,.118,2),(.66,.09,1),(.66,0,1)],a,.505,.91,24,.48)
        carve([(.659,.071,0),(.68,.066,3),(.69,.047,4),(.69,0,5)],a,.505,.67,8)
        for j in (-1,1):
            carve([(.12,.094,0),(.215,.104,1),(.255,.094,3),(.37,.083,1),
                   (.415,.061,2),(.423,0,1)],a+.46*j,.56,.85,12,.64)
        for j in range(5):
            carve([(.30,.027,0),(.337,.026,3),(.35,.02,4),(.35,0,3)],
                  a+.6+j*.095,.59,1,8)
    # Asymmetric three-prong crystal and a front keystone mark rotation.
    for i in range(9):
        carve([(.36,.051,5),(.429+.018*(i%3),.043,6),(.50+.02*(i%3),0,7)],
              i*2*np.pi/9,.19,.85,5)
    carve([(.36,.11,5),(.54,.144,6),(.61,.12,5),(.772,0,7)],.2,sides=7)
    carve([(.13,.05,0),(.24,.05,3),(.29,.04,4),(.34,0,5)],0,.684,.66,6)
    v,b=m.finish()
    # Continuous planar UVs per dominant axis, within padded atlas cells.
    p=np.asarray(m.tris)
    normal=np.cross(p[:,1]-p[:,0],p[:,2]-p[:,0])
    k=np.array(m.cells)
    for axis,(u,w) in enumerate(((2,1),(0,2),(0,1))):
        ids=(abs(normal).argmax(1)==axis)&(k!=8)
        uv=(p[ids][:,:,[u,w]]+[.76,.76 if w==2 else .14])/1.55
        v['f2'].reshape(-1,3,2)[ids]=(uv+np.stack((k[ids]%4,k[ids]//4),1)[:,None,:])/4
    return v,b

@lru_cache(None)
def atlas():
    rng=np.random.default_rng(10004)
    y,x=np.mgrid[:1024,:1024]
    h=sum(gaussian_filter(rng.standard_normal(x.shape),s)*s for s in (.8,3,12,36))
    vein=np.exp(-abs(np.sin(.033*x+.072*y+2*h)) * 13)
    rock=h*17-24*vein
    pal=np.array([[26,32,47],[56,68,85],[107,123,138],[144,98,54],
                  [244,194,111],[12,153,170],[50,224,232],[186,255,245],
                  [0,0,0]]+[[20,27,37]]*7)
    k=x//256+4*(y//256)
    d=pal[k]+rock[...,None]
    dy,dx=np.gradient(rock)
    n=np.stack((128-dx*1.6,128-dy*1.6,250+0*x),2)
    mix=np.stack((np.where(k<3,180,65)+rock,np.where((k==3)|(k==4),172,14),255+0*x),2)
    f=np.clip((np.hypot(x[:256,:256]-128,y[:256,:256]-128)-74)/52,0,1)[...,None]
    d[512:768,:256]=[6,10,16]+f*[21,28,34]
    n[512:768,:256]=[128,128,255]
    return {s:Image.fromarray(np.clip(a,0,255).astype('uint8')).convert('RGBA') for s,a in zip('dnm',(d,n,mix))}

def install(c,models):
    c.pack(NAMES[0],NAMES[0],*geometry())
    for mid,name in zip((134293101,134293114,134293115),NAMES):
        models[mid]=name
        c.meshes[name]=c.meshes[NAMES[0]]
    original=c.texture
    def texture(name,slot):
        if name not in NAMES:return original(name,slot)
        im=atlas()[slot]
        if slot!='d' or name==NAMES[0]:return im
        a=np.array(im)
        tint=(.09,1.65,.42) if name==NAMES[1] else (1.75,.09,.06)
        a[:,:,:3]=np.clip((a[:,:,:3].max(2,keepdims=True)*.85+38)*tint,0,255)
        return Image.fromarray(a)
    c.texture=texture
