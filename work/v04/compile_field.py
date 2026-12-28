"""Offline compiler for the two static FBX poses and a seamless basalt surface."""
import sys, types, struct, hashlib
from pathlib import Path
import numpy as np
from PIL import Image

out = Path(__file__).parent/'field'
out.mkdir(exist_ok=True)
a = Path(sys.argv[1])
sys.modules['fb'] = types.ModuleType('fb')
sys.modules['fb'].__path__ = [str(next((a.parent/'tools/portable-blender').rglob('parse_fbx.py')).parent)]
from fb import parse_fbx

def child(node, key):
    return next(x for x in node.elems if x.id == key)

def array(node, key, n):
    return np.array(child(node,key).props[0]).reshape(-1,n)

def geometry(path, width):
    doc = child(parse_fbx.parse(str(path))[0], b'Objects')
    g, = [x for x in doc.elems if x.id == b'Geometry']
    idx = array(g,b'PolygonVertexIndex',3)
    assert (idx[:,2]<0).all() and (idx[:,:2]>=0).all()
    idx[:,2] = -1-idx[:,2]
    pos = array(g,b'Vertices',3)[idx.ravel()][:,[0,2,1]]
    pos *= width / np.ptp(pos[:,0])
    def layer(key):
        e = child(g,b'LayerElement'+key)
        data = array(e,key+b's',3)
        if child(e,b'ReferenceInformationType').props[0]==b'IndexToDirect':
            data = data[array(e,key+b'sIndex',1).ravel()]
        assert np.allclose(np.linalg.norm(data,axis=1),1,atol=.001)
        return data[:,[0,2,1]]
    e = child(g,b'LayerElementUV')
    uv = array(e,b'UV',2)[array(e,b'UVIndex',1).ravel()]
    uv[:,1] = 1-uv[:,1]
    return pos,layer(b'Normal'),layer(b'Tangent'),-layer(b'Binormal'),uv

def save(name,folder,ext,data):
    pos,n,t,b,uv = data
    count = len(pos)
    assert count < 65536 and count%3 == 0
    stream = bytearray(struct.pack('<%dH'%count,*range(count)))
    for p,v,tex in zip(pos,n,uv):
        stream.extend(struct.pack('<3f4B2f',*p,*np.rint(127.5+127.49*v).astype(int),0,*tex))
    for x,y in zip(t,b):
        stream.extend(struct.pack('<8h',*np.rint(np.r_[x,1,y,1]*32766).astype(int)))
    if name=='AbyssBasalt':
        stream[:12]=struct.pack('<6H',0,2,1,3,5,4)
    assert len(stream)==42*count
    (out/(name+'.mesh')).write_bytes(stream)
    for slot in 'dnm':
        with Image.open(folder/(name+'_'+slot+ext)) as im:
            im.save(out/(name+'_'+slot+'.png'))
    print(name,count//3,pos.min(0),pos.max(0),hashlib.sha256(stream).hexdigest())

for path in (a/'alternatives/dense/assets').glob('*/Y3/*Field.fbx'):
    save(path.stem,path.parent,'.tga',geometry(path,1.47 if 'Hollow' in path.name else 1.65))
uv=np.array([[0,0],[1,0],[1,1],[0,0],[1,1],[0,1]])
pos=np.c_[uv[:,0]*128-64,np.full(6,.012),64-uv[:,1]*128]
save('AbyssBasalt',a/'environment/tiles','.png',(pos,*[np.tile(v,(6,1)) for v in ([0,1,0],[1,0,0],[0,0,-1])],uv*16))
