"""Fixed 9901 image-space masks, independent engine and window samples."""
from run import *
from holistic.measure import contact,lum,delta,regions,actors
from PIL import Image
import numpy as np
from fusion_assets import cache
boxes=[regions[2],regions[3],[1110,822,1640,660]]
def measure(key):
    path=report/key
    verify_run(path,'fusion',29)
    log=(path/'fusion.log').read_text('utf8')
    shots=re.findall(r'FUSION_NODE shot=(\d+) zone=(\d) x=(\S+) y=(\S+) screen=1280.00,720.00 model=(\d+) left=(\d+)',log)
    assert [int(k[0]) for k in shots]==list(range(15,30))
    assert [i[2:4] for i in shots[:6]]==[i[2:4] for i in shots[6:12]]
    assert all(i[-1]=='0' for i in shots[6:12]) and all(int(i[-1])>0 for i in shots[12:])
    result=dict(nodes=shots,rockBoxes=boxes)
    for s in 'ew':
        def img(j):return Image.open(path/f'fusion-{s}{j}.png').convert('RGB')
        def rgb(j):return np.asarray(img(j))
        rock=[delta(rgb(j),box) for j,box in zip([6,7,4],boxes)]
        foot=[]
        removal=[]
        for j in range(15,21):
            scale=1 if j%2 else 1.42
            a=rgb(j)
            foot.append(contact(a,scale))
            y,x=np.mgrid[-140:140,-140:140]
            r=np.hypot(x,y/.93)/scale
            m=(y>abs(x)*.62)&(x>=(-18 if scale>1 else -130))&(r>36)&(r<46)
            def light(v):return lum(v[580:860,1140:1420])[m].mean()
            removal.append(float(light(rgb(j+6))-light(a)))
        for j in range(15,30):
            img(j).crop((1100,582,1460,842)).save(path/f'foot-{s}{j}.png')
        for j in [1,4,6,7,12,13,14]:
            img(j).resize((640,360),Image.Resampling.LANCZOS).save(path/f'{s}{j}.jpg',quality=92)
        result[s]=dict(rock=rock,foot=foot,removed=removal,regen=[contact(rgb(j),1) for j in range(27,30)],actors=[abs(delta(rgb(1),k)) for k in actors])
        print(key,s,result[s])
    (path/'metrics.json').write_text(json.dumps(result,indent=2))
    if key!='control':
        for name in ['AmberrootField','Vein1','MossTree','Vein2','TempleTree','Vein3','Spent']:
            data=(cache/f'{name}.mesh').read_bytes()
            n=len(data)//42
            uv=np.frombuffer(data,'3f,4u1,2f',n,n*2)['f2']
            cells=((uv*8).astype(int)%4)@[1,4]
            assert np.isin(cells,[9,10]).any()==(name!='Spent')
        assert all(min(result[s]['foot'])>0 for s in 'ew')
if __name__=='__main__':
    for key in sys.argv[1:]:measure(key)
