from pathlib import Path
import numpy as np
field=Path(__file__).resolve().parent/"field"

def components(name):
    data=(field/(name+'.mesh')).read_bytes()
    count=len(data)//42
    stream=np.frombuffer(data,'3f,4u1,2f',count,2*count)
    v=stream['f0']
    pos,idx=np.unique(v,axis=0,return_inverse=True)
    t=idx.reshape(-1,3)
    labels=np.arange(len(pos))
    while True:
        prev=labels.copy()
        np.minimum.at(labels,t.ravel(),np.repeat(labels[t].min(1),3))
        labels=labels[labels]
        if np.array_equal(labels,prev):break
    _,part=np.unique(labels[t[:,0]],return_inverse=True)
    lo=np.full((part.max()+1,3),np.inf)
    hi=-lo.copy()
    np.minimum.at(lo,part,v.reshape(-1,3,3).min(1))
    np.maximum.at(hi,part,v.reshape(-1,3,3).max(1))
    return v,part,(lo+hi)*.5,hi-lo,stream['f2']
