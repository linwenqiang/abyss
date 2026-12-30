from run import *
from PIL import Image
import numpy as np, math,cv2
cv2.setNumThreads(1)
p=report/sys.argv[1]
def coords(name):
    return [tuple(map(float,s.split()[-3:])) for s in (p/(name+'.log')).read_text('utf8').splitlines() if 'P0SHOT ' in s]
base=coords('fusion')
wide=coords('wide')
log=(p/'wide.log').read_text('utf8')
spans=list(map(float,re.findall(r'zoom=5500.0 distance=34 .*?far=1000 span=([\d.]+)',log)))
assert len(spans)==9
rows=[]
for i,k in enumerate([1,*range(4,12)],1):
    x,y,d=wide[i-1]
    assert base[k-1]==(x,y,26) and d==34
    eye=720*1000/(math.tan(math.radians(17.5))*4200/2650*spans[i-1])
    assert abs(eye-5500*2650/4200)<2
    r=dict(focus=[x,y],eye=eye,span=spans[i-1])
    for s in 'ew':
        im=Image.open(p/f'wide-{s}{i}.png').convert('RGB')
        im.resize((480,270),Image.Resampling.LANCZOS).save(p/f'lens-{s}{i}.jpg',quality=92)
        a=np.asarray(im)
        hsv=cv2.cvtColor(a,cv2.COLOR_RGB2HSV)
        grass=cv2.inRange(hsv,(40,95,35),(53,210,108))
        r[s]=[int(cv2.morphologyEx(grass,cv2.MORPH_OPEN,np.ones((24,24),'u1')).sum()//255)]
        for roi in (a[:160,:240],a[:160,-240:],a[-160:,:240],a[-160:,-240:]):
            r[s].append([round(float(roi.mean()),2),round(float(roi.std()),2)])
    rows.append(r)
print(rows)
(p/'lens.json').write_text(json.dumps(rows,indent=2))
for s in 'ew':
    for k in [1,6,7,4]:
        for root in [p,report/'control']:
            im=Image.open(root/f'fusion-{s}{k}.png')
            x,y={1:(944,492),6:(1040,234),7:(944,492),4:(830,230)}[k]
            im.crop((x,y,x+672,y+420)).save(root/f'detail-{s}{k}.png')