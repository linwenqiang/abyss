"""Registered, repeatable raw-image measurements from the isolated dual-source tours."""
from pathlib import Path
import numpy as np
from PIL import Image
import json,cv2 as cv,re,hashlib,sys
here=Path(__file__).resolve().parents[1]
out=here.parents[1]/'outputs/V0.20-holistic-biomes'
cv.setNumThreads(1)
regions=[[1120,810,1900,605],[1020,540,1140,980],[1780,620,820,620],[800,810,970,350],[540,510,900,1040],[1510,480,710,670],[1750,970,850,575],[640,960,1720,420]]
actors=[[2130,689,2010,689],[1260,673,1190,673],[1350,700,1340,805]]
def lum(a):return a@[.2126,.7152,.0722]
def roi(a,x,y):return a[y:y+40,x:x+40]
def delta(a,box):
    x,y,u,v=box
    return float(lum(roi(a,x,y)).mean()-lum(roi(a,u,v)).mean())
def contact(a,scale):
    # Forward-facing sector below the model. The ore's left is occluded by a moving sac.
    y,x=np.mgrid[-140:140,-140:140]
    r=np.hypot(x,y/.93)/scale
    sector=(y>abs(x)*.62)&(x>=(-18 if scale>1 else -130))
    z=lum(a[580:860,1140:1420])
    inner=sector&(r>36)&(r<46)
    outer=sector&(r>57)&(r<68)
    return float(z[outer].mean()-z[inner].mean())
def grass(a):
    hsv=cv.cvtColor(a,cv.COLOR_RGB2HSV)
    mask=cv.inRange(hsv,(29,60,20),(75,255,210))
    mask[:270,:220]=0
    mask[1020:,:]=0
    return int(np.count_nonzero(cv.morphologyEx(mask,cv.MORPH_OPEN,np.ones((12,12),'u1'))))
def measure(i):
    d=out/f'v{i}'
    log=(d/'tour.log').read_text('utf8')
    assert 'FOOT 12 1280.00 720.00 -860.00 105.00' in log and 'FOOT 13 1280.00 720.00 -2860.00 -1895.00' in log
    result=dict(clouds=int(re.search(r'clouds=(\d+)',log)[1]))
    assert result['clouds']<=4
    for s in 'ew':
        def image(j):
            im=Image.open(d/f'tour-{s}{j}.png').convert('RGB')
            assert im.size==(2560,1440)
            return im
        def read(j):return np.asarray(image(j))
        camp=read(1)
        result[s]=r=dict(contrast=[abs(delta(camp,k)) for k in actors],contact=[contact(read(j),scale) for j,scale in [(12,1),(13,1.42)]],edges=[],green=[])
        for j,box in enumerate(regions,4):
            a=read(j)
            r['edges'].append(delta(a,box))
            r['green'].append(grass(a))
            if j==6:
                hue=[cv.cvtColor(roi(a,x,620),cv.COLOR_RGB2HSV)[:,:,0].mean()*2 for x in range(1660,1980,40)]
                r['hue']=float(max(hue)-min(hue))
            image(j).resize((640,360),Image.Resampling.LANCZOS).save(d/f'{s}{j}.jpg',quality=91)
        r['gap']=float(np.mean(r['edges']))
        for j,(x,y,w,h) in [(12,(1050,540,460,330)),(13,(1050,540,460,330)),(14,(430,425,460,330)),(1,(960,710,640,360))]:
            image(j).crop((x,y,x+w,y+h)).save(d/f'foot-{s}{j}.png')
        image(6).resize((960,540)).save(d/f'cover-{s}.jpg',quality=94)
    if i:result['seams']=json.loads((d/'seams.json').read_bytes())
    else:
        tile=lum(np.asarray(Image.open(here/'field/Shelf_d.png')))
        result['seams']=[[float(abs(z[0]-z[-1]).mean()),*[float(np.vstack([z[:n],z[-n:]]).mean()-np.vstack([z[n:3*n],z[-3*n:-n]]).mean()) for n in (8,16,32,48)]] for z in (tile,tile.T)]
        Image.fromarray(np.tile(np.asarray(Image.open(here/'field/Shelf_d.png')),(3,3,1))).save(d/'mosaic.png')
    Image.open(d/'mosaic.png').resize((768,768)).save(d/'tile.jpg',quality=92)
    (d/'metrics.json').write_text(json.dumps(result,indent=2))
    print(i,result['e'],flush=True)
if __name__=='__main__':
    for v in sys.argv[1:]:measure(int(v))
