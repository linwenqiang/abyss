"""Compile Blender vertex pigments and radiance into Y3 ramp materials and native streams."""
from pathlib import Path
import json
import numpy as np
from PIL import Image

here=Path(__file__).resolve().parent
field=here/'field'
batches={k:[] for k in ('Veil','Dew','Fronds','Crags','Hearth')}
metadata={}
def unit(x):
    return x/np.maximum(np.linalg.norm(x,axis=1,keepdims=True),1e-8)

def groups(v,t):
    labels=np.arange(len(v))
    for _ in range(100):
        old=labels.copy()
        np.minimum.at(labels,t.ravel(),np.repeat(labels[t].min(1),3))
        labels=labels[labels]
        if np.array_equal(old,labels):break
    return labels

def veil_uv(v,t,p):
    # Flatten each cap along its two principal axes and fit its scalloped rim.
    labels=groups(v,t)
    uv=np.empty((len(v),2))
    for label in np.unique(labels):
        k=labels==label
        q=v[k]-v[k].mean(0)
        axes=np.linalg.eigh(q.T@q)[1]
        if abs(axes[2,0])<.65:
            uv[k]=[.5,.92]
            continue
        ab=q@axes[:,1:]
        ab-=.5*(ab.max(0)+ab.min(0))
        ab/=np.maximum(np.ptp(ab,axis=0)*.5,.01)
        theta=np.arctan2(ab[:,1],ab[:,0])
        r=np.linalg.norm(ab,axis=1)
        radius=np.max(r[None,:]*np.maximum(0,np.cos(theta[:,None]-theta[None,:]))**16,axis=1)
        u=.25 if p[k,0].mean()>.055 else .75
        uv[k]=ab/np.maximum(radius[:,None],.1)*.226+[u,.38]
    return uv

def add(name,tri,n,p,g,cap=None):
    # The lookup uses luminosity on U and a hue ramp on V. Keep the original
    # per-vertex radial pattern, including the luminous ridges of the veil.
    v=tri.reshape(-1,3)
    if name=='Hearth':
        h=np.clip(g[:,0]*.27,0,1)
        l=np.clip(.22+p[:,0]*1.2+g[:,0]*.65,.1,1)
    elif name=='Crags':
        h=np.clip(p[:,1]*6,0,1)
        l=np.clip(np.sqrt(p.max(1))*.98,0,1)
    elif name=='Fronds':
        h=np.clip(g.max(1)*1.4,0,1)
        l=np.clip((np.sqrt(p.max(1))*1.08+g.max(1)*.46)*np.clip(v[:,2]*1.16+.52,.58,1),.09,1)
    else:
        h=np.clip((p[:,1]+g[:,1])/(p[:,2]+g[:,2]+.001)*1.52-.48,0,1)
        l=np.clip(.12+.52*p.max(1)+g.max(1)*1.85,0,1)
    uv=np.c_[l*.986+.007,h*.986+.007]
    if cap is not None:uv=cap
    normal=unit(n)
    normal[np.linalg.norm(normal,axis=1)<.5]=[0,0,1]
    tangent=unit(np.cross(np.where((abs(normal[:,0])>.85)[:,None],[0,1,0],[1,0,0]),normal))
    bitangent=np.cross(normal,tangent)
    batches[name].append((v,normal,tangent,bitangent,uv))

for i in range(1,9):
    with np.load(here/'private'/f'grotto{i}.npz') as d:
        v,t,n,p,g=[d[k] for k in ('v','t','n','pigment','glow')]
    ctr=v[t].mean(1)
    x,y,z=ctr.T
    def emit(name,mask,hearth=None):
        idx=t[mask].ravel()
        q=v[idx].copy()
        norm=n[idx].copy()
        if hearth:
            sx,sy,dx,dy=hearth
            q[:,:2]=(q[:,:2]-[sx,sy])*.82+[dx,dy]
            q[:,2]=q[:,2]*.82+.01
        else:
            # The two northern ore sites sit directly under the mockup's canopy.
            # Lift the bank and compress only its outer edge to open both sight lines.
            px,py=q[:,0].copy(),q[:,1].copy()
            edge=np.clip((abs(px)-5)/5,0,1)
            north=np.clip((py+3.5)/9,0,1)
            q[:,1]+=edge*north*np.clip(3.7-.21*(py-5),1.9,3.7)
            q[:,1]+=np.clip((-py-6)/4,0,1)*1.15
            q[:,0]+=np.sign(px)*edge*north*.68
            # Open the five eastern gates and the southern ambush lane.
            if name in ('Fronds','Crags'):
                q[:,0]+=np.clip((px-7)/4,0,1)*np.clip((10-abs(py))/4,0,1)*3.25
                q[:,1]-=np.clip((-py-7)/4,0,1)*np.clip((6-abs(px+2.65))/3,0,1)*2.8
                q[:,2]*=np.where(px>7,.74,1.)
            if name in ('Veil','Dew'):
                q[:,0]+=np.clip((px-10)/4,0,1)*np.clip((7-abs(py))/4,0,1)*1.6
            q[:,0]=q[:,0]*1.025-2.6
            q[:,1]=q[:,1]*1.04-1.05
            q[:,2]=q[:,2]*.76+.08
        if name=='Crags':
            tri=q.reshape(-1,3,3)
            flat=unit(np.cross(tri[:,1]-tri[:,0],tri[:,2]-tri[:,0]))
            norm=unit(norm*.2+np.repeat(flat,3,axis=0)*.8)
        add(name,q,norm,p[idx],g[idx],veil_uv(v,t,p)[idx] if name=='Veil' else None)
    camp=np.zeros(len(t),bool)
    if i in (1,2,4,7):
        for a,b,r,dx,dy in ((-5.87,-2.58,1.17,-5.8,-3.15),(1.22,-.61,1.05,.45,-3.55)):
            mask=(x-a)**2+(y-b)**2<(r*1.06)**2
            emit('Hearth',mask,(a,b,dx,dy))
            camp|=mask
    if i in (2,7):continue
    mask=(~camp)&((x*x+y*y)>54)&(abs(x)<24)&(abs(y)<16.5)
    if i in (3,4,6):
        # Remove the small satellite cap and its pearls over the NW mine.
        mask &= ~(((x+11.69)**2+(y-5.46)**2<1.04**2)&(z<1.52))
    if i in (1,8):
        emit('Crags',mask)
    elif i==3:
        emit('Veil',mask)
    elif i==4:
        # Each spore is an octahedron. Retain the biggest sparks and cap pearls.
        sel=np.ptp(v.reshape(-1,6,3),axis=1).max(1)>.065
        emit('Dew',mask & np.repeat(sel,8))
    elif i==6:
        emit('Dew',mask & (z>.22))
    else:
        emit('Fronds',mask)
        # Small cuttings from the glowing understorey. Never spawn extra units.
        idx=t[(abs(x+16)<.6)&(abs(y-1)<.6)].ravel()
        seed=v[idx]-v[idx].mean(0)
        seed[:,2]-=seed[:,2].min()
        mines=[(-765,105),(-490,-405),(50,-505),(-380,630),(-1530,-770),
               (-935,-780),(-135,-950),(630,-895),(1375,-650),(-1475,-150),
               (-1360,555),(-900,890),(250,850),(950,795)]
        for j,(mx,my) in enumerate(mines):
            a=j*2.39996
            c,s=np.cos(a),np.sin(a)
            rot=np.array([[c,s,0],[-s,c,0],[0,0,1]])
            q=seed@rot*[.59,.59,.35]+[mx/100+c*.89,-my/100+s*.89,.018]
            add('Fronds',q,n[idx]@rot,p[idx]*.58,g[idx]*.16)

def palette(name):
    y,x=np.indices((256,256))/255.
    low,high={'Veil':([152,109,248],[12,240,227]),'Dew':([173,147,254],[96,238,254]),
              'Crags':([17,65,103],[28,128,151]),'Fronds':([37,178,223],[125,238,232]),
              'Hearth':([204,99,49],[255,175,45])}[name]
    c=(np.array(low)+(np.array(high)-low)*y[...,None])*x[...,None]
    if name=='Veil':
        u=(x%0.5-.25)/.226
        v=(y-.38)/.226
        r=np.hypot(u,v)
        a=np.arctan2(v,u)+.07*r
        ridge=(.5+.5*np.cos(a*11+.71*np.sin(4*a)+.62*np.cos(3*a)*r))
        ray=ridge**7
        rim=np.exp(-((r-.963)/.047)**2)
        heart=np.exp(-r*6)
        c=np.where((x<.5)[...,None],[62,54,117],[8,76,89])*(.64+.50*ridge+.16*r+.26*u-.31*v+.04*np.sin(36*u+19*v)*np.cos(33*v))[...,None]
        c+=np.where((x<.5)[...,None],[114,134,148],[86,134,123])*(.91*heart+.32*ray*(1.25-r)+rim*.42)[...,None]
        # Tiny pearls on the ridge tips, independent of subpixel triangle coverage.
        tip=np.exp(-((r-.947)/.027)**2)*ridge**52
        c+=tip[...,None]*np.array([178,176,168])
        c[r>1.07]=[23,42,67]
    if name in ('Dew','Fronds'):
        c+=np.clip((x-.68)*3.1,0,1)[...,None]*(255-c)*(.25 if name=='Dew' else .12)
    if name=='Hearth':
        c[:,:,0]+=y*182
        c[:,:,1]+=y**3*54
        c[:,:,2]+=y**4*95
    return np.clip(c,0,255).astype('u1')

for name,parts in batches.items():
    v,n,t,b,uv=[np.concatenate(series) for series in zip(*parts)]
    count=len(v)
    assert count%3==0 and count<65536,(name,count)
    # Blender +Y points up-screen. Native map Y increases down-screen.
    def native(vec):
        return vec[:,[0,2,1]]*[1,1,-1]
    stream=np.empty(count,dtype=[('pos','<3f'),('normal','4u1'),('uv','<2f')])
    stream['pos']=native(v)
    stream['normal'][:,:3]=np.rint(127.5+127.49*native(n))
    stream['normal'][:,3]=0
    stream['uv']=uv
    dirs=np.rint(np.c_[native(t),np.ones(count),native(b),np.ones(count)]*32766).astype('<i2')
    indices=np.arange(count,dtype='<u2').reshape(-1,3)[:,[0,2,1]]
    data=indices.tobytes()+stream.tobytes()+dirs.tobytes()
    assert len(data)==count*42
    (field/(name+'.mesh')).write_bytes(data)
    Image.fromarray(palette(name)).save(field/(name+'_d.png'))
    for ch,rgb in [('n',(128,128,255)),('m',(196,5,255))]:
        Image.new('RGB',(256,256),rgb).save(field/(name+'_'+ch+'.png'))
    metadata[name]=count//3
    print(name,count//3)
(field/'grotto.json').write_text(json.dumps(metadata,indent=2)+'\n',encoding='utf8')
