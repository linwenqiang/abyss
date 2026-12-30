"""Cross-check original UVs, index order, light settings and both native HUD payloads."""
from run import *
from field_assets import chunks as c
import numpy as np
from collections import Counter
import polished,build
def verify(root):
    stats=read(report/'originals.json')
    batches=read(polished.cache/'layout.json')
    counts=Counter()
    for mid,x,y,w,leaf,source,z in batches:
        name='Fine'+str(mid)
        counts[source]+=len(c.meshes[name])//126
        assert c.texture(name,'d').size==tuple(stats[source]['texture'])
    assert all(counts[k]==stats[k]['faces']*4 for k in ('Veil','Dew','Fronds','Crags','Rim'))
    v,b=c.read('AmberrootField')
    original=(c.field/'AmberrootField.mesh').read_bytes()
    checks={}
    for name in ('AmberrootField','Vein1','MossTree','Vein2','TempleTree','Vein3','Spent'):
        data=c.meshes[name]
        n=len(data)//42
        assert n==20460+(0 if name=='Spent' else 30)
        assert data[:40920]==original[:40920]
        if name!='Spent':
            q=np.frombuffer(data,'3f,4u1,2f',len(v),n*2).copy()
            q['f2'][:,0]*=2
            assert np.array_equal(v,q)
            assert data[26*n:26*n+b.nbytes]==b.tobytes()
            assert all(c.texture(name,s).size==(2048,1024) for s in 'dnm')
            checks[name]=hashlib.sha256(c.texture(name,'d').crop((0,0,1024,1024)).tobytes()).hexdigest()
    assert len(set(checks.values()))==6
    mp=root/'AbyssV020_10002/maps/EntryMap'
    gmp,=mp.glob('*.gmp')
    raw=build.check.parse(gmp.read_bytes())[1]
    hud=build.check.unpack(raw[10])
    effect=build.check.unpack(raw[26])
    assert effect['bloom']['bloom_strength']==.65
    for name,keys in polished.hidden.items():
        preset,=[e for e in hud['ui_data'] if e['name']==name]
        for d in (preset,read(mp/'ui'/f'{name}.json')):
            assert d['auto_create'] and not d['visible']
            items={item['name']:item for item in d['children']}
            assert all(not items[k]['visible'] for k in keys)
            if name=='GameHUD':
                assert not any(e['visible'] for e in items['mini_map']['children'] if e['name'] in ('pin_btn','notice_btn'))
    result=dict(gmp=sha(gmp),originals=stats,batches=len(batches),copies=counts,albedo=checks,bloom=.65)
    (report/'assets.json').write_text(json.dumps(result,indent=2))
    print('PASS',result['gmp'],counts)
if __name__=='__main__':verify(Path(sys.argv[1]))