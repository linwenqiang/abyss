"""Native-10002: original geometry, dedicated full-resolution native materials."""
import json,hashlib
from pathlib import Path
from collections import defaultdict
from functools import lru_cache
import numpy as np
from PIL import Image
import fusion_assets as world
here=Path(__file__).resolve().parent
cache=here/'private/polished'
report=here.parents[1]/'outputs/V0.20/验真/10002'
hidden={'GameHUD':{'main','player_attr_list','hero_list','game_time','bag','store','tips_node','setting_btn'},
        'CommandHUD':{'block','compact','stock'}}
def hide_defaults(hud,mp):
    for d in hud['ui_data']:
        name=d['name']
        if name not in hidden:continue
        assert d['auto_create']
        d['visible']=False
        kids={k['name']:k for k in d['children']}
        for k in hidden[name]:kids[k]['visible']=False
        if name=='GameHUD':
            for item in kids['mini_map']['children']:
                if item['name'] in ('pin_btn','notice_btn'):item['visible']=False
        if mp:
            path=mp/'ui'/f'{name}.json'
            loose={'ui_data':[json.loads(path.read_bytes())]}
            hide_defaults(loose,None)
            path.write_text(json.dumps(loose['ui_data'][0],ensure_ascii=False,indent=4),'utf8')
def bake(c):
    cache.mkdir(exist_ok=True,parents=True)
    report.mkdir(exist_ok=True,parents=True)
    layout=[]
    counts={}
    for source,expected in [('Veil',19064),('Dew',9597),('Fronds',20410),('Crags',14440),('Rim',None)]:
        groups=defaultdict(list)
        total=0
        for v,b in (c.outer if source=='Rim' else c.pieces(source)):
            total+=len(v)//3
            p=v['f0']
            q=(p.min(0)+p.max(0))/2
            if source in ('Veil','Dew'):q=c.caps[np.argmin(np.sum(((c.caps-q)*[1,.55,1])**2,axis=1))]
            x,z=q[0],q[2]
            zone=world.zone(x,z)
            a,d=np.floor(np.array([x,z])/18).astype(int)
            phase=int(1+(a*5+d)%6) if source in ('Veil','Dew','Fronds') else 0
            for i in (a,a+1):
                for j in (d,d+1):
                    groups[int(np.clip(i*1800,-5600,5600)),int(np.clip(j*1800,-5600,5600)),phase,zone].append((v,b))
        assert expected is None or total==expected
        assert total*4==sum(len(v)//3 for parts in groups.values() for v,b in parts)
        counts[source]=total
        for (x,y,w,z),parts in sorted(groups.items()):
            v,b=(np.concatenate(g) for g in zip(*parts))
            v['f0']-=[x/100,0,y/100]
            mid=134298000+len(layout)
            name='Fine'+str(mid)
            c.pack(name,source,v,b)
            (cache/(name+'.mesh')).write_bytes(c.meshes[name])
            layout.append([mid,x,y,w,int(source=='Fronds'),source,z])
    for k,n in [('Hearth',5202),('AmberrootField',6820)]:
        assert len(c.read(k)[0])==n*3
        counts[k]=n
    (cache/'layout.json').write_text(json.dumps(layout))
    (here/'src/polished_layout.lua').write_text('-- Full resolution parts and matching wind phases.\nreturn {\n'+''.join('    {%d,%d,%d,%d,%d},\n'%tuple(r[:5]) for r in layout)+'}\n','utf8')
    print(len(layout),counts,flush=True)
    manifest={k:dict(faces=n,texture=Image.open(c.field/(k+'_d.png')).size,mesh=hashlib.sha256((c.field/(k+'.mesh')).read_bytes()).hexdigest() if k!='Rim' else 'frontier') for k,n in counts.items()}
    (report/'originals.json').write_text(json.dumps(manifest,indent=2))

def install(c,models):
    for key in list(models):
        if key==134293128 or 134294000<=key<=134295003:del models[key]
    models.update({134293116:'Vein1',134293117:'Vein2',134293118:'Vein3',134293119:'MossTree',134293120:'TempleTree',134293121:'Spent'})
    world.ground(c,models)
    materials={}
    for mid,x,y,w,leaf,source,z in json.loads((cache/'layout.json').read_bytes()):
        name='Fine'+str(mid)
        models[mid]=name
        c.meshes[name]=(cache/(name+'.mesh')).read_bytes()
        materials[name]=(source,z,False)
    for i,name in enumerate(['AmberrootField','MossTree','TempleTree','Vein1','Vein2','Vein3']):
        z=i%3+1
        ore=i>=3
        v,b=c.read('AmberrootField')
        v['f2'][:,0]*=.5
        # Preserve the whole 1024x1024 UV island. Only the second half carries the soft footprint.
        # Opaque native PBR does not honour albedo alpha. Taper coverage
        # geometrically with subpixel wedges, retaining one draw and one UV island.
        segments=256
        theta=np.arange(segments)*2*np.pi/segments
        def ring(angle,r):
            return np.stack((np.cos(angle)*r,np.sin(angle)*r),axis=-1)
        left=ring(theta,.62)
        right=np.roll(left,-1,axis=0)
        tip=ring(theta+np.pi/segments,1.05+.035*np.sin(13*theta))
        xz=np.stack((left,np.zeros_like(left),right,left,right,tip),axis=1).reshape(-1,2)
        shadow=np.zeros(len(xz),dtype=v.dtype)
        shadow['f0'][:,[0,2]]=xz*[1.07,.93]
        shadow['f0'][:,1]=.024
        shadow['f1'][:,:3]=[128,254,128]
        shadow['f2']=xz*[.219,.438]+[.75,.5]
        base=np.tile(np.array([32766,0,0,32766,0,0,-32766,32766],dtype='<i2'),(len(xz),1))
        # Source model has forward winding, the footprint uses the field winding.
        ids=np.arange(len(shadow)).reshape(-1,3)[:,[0,2,1]].ravel()
        c.pack(name,'AmberrootField',np.concatenate([v,shadow[ids]]),np.concatenate([b,base[ids]]),False)
        materials[name]=('AmberrootField',z,ore)
    v,b=c.read('AmberrootField')
    v['f0']*=[.48,.14,.48]
    c.pack('Spent','AmberrootField',v,b,False)
    old=c.texture
    @lru_cache(None)
    def tint(source,z,ore,slot):
        im=Image.open(c.field/f'{source}_{slot}.png').convert('RGBA')
        a=np.asarray(im).copy()
        if slot=='d':
            rgb=a[:,:,:3].astype('f')
            if ore:
                light=rgb.max(2,keepdims=True)
                rgb=.22*rgb+.98*light*np.array([[.33,.94,1.12],[.48,1.05,.80],[1.14,.86,.36]][z-1])
            elif z==2:
                rgb=rgb[:,:,[0,2,1]]*[.76,1.01,.79]+rgb[:,:,[2,0,0]]*[.11,.14,.14]
            elif z==3:
                gold=np.clip((rgb[:,:,0:1]-rgb[:,:,1:2]+8)/60,0,1)
                rgb=rgb*[.88,.88,1.03]*(1-gold)+rgb.max(2,keepdims=True)*[1.05,.81,.47]*gold
            a[:,:,:3]=np.clip(rgb,0,255)
        if slot=='m':
            a[:,:,0]=np.clip(a[:,:,0].astype('f')*[1,.86,1.05][z-1],0,255)
        if source!='AmberrootField':return Image.fromarray(a)
        assert im.size==(1024,1024)
        tile=np.empty_like(a)
        if slot=='d':
            y,x=np.mgrid[-512:512,-512:512]
            r=np.hypot(x/8,y/6.96)
            f=world.smooth((55-r)/13)[...,None]
            tile[:,:,:3]=np.rint(np.array([[25,42,59],[24,44,46],[25,31,43]][z-1])*(1-f)+f*[5,9,14])
            tile[:,:,3]=np.rint(156*f[:,:,0])
        else:tile[:]=[128,128,255,255] if slot=='n' else [200,7,255,255]
        return Image.fromarray(np.concatenate([a,tile],axis=1))
    def texture(name,s):
        return tint(*materials[name],s) if name in materials else old(name,s)
    c.texture=texture

if __name__=='__main__':
    import field_chunks
    bake(field_chunks)