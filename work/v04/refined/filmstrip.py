from run import *
import numpy as np,cv2
cv2.setNumThreads(1)
dst=Path(sys.argv[1]) if len(sys.argv)>1 else report/'cold'
raw=here/'private'/read(dst/'launch.json')['session']
assert 'HUD_COMMITTED f8=false' in (dst/'engine.log').read_text('utf8')
states=[s.split(',') for s in (raw/'states.csv').read_text().splitlines()]
t=np.loadtxt(raw/'living.csv',delimiter=',')[:,1]
video=np.memmap(raw/'living.bgra',dtype='u1',mode='r').reshape(-1,1440,2560,4)
assert len(t)==len(states)==len(video)
markers=[next(i for i,row in enumerate(states) if row[j]=='True') for j in (2,3,4)]
t-=t[markers[0]]
assert t[-1]>=2000 and t[0]<0
ids=np.where((t>=-350)&(t<=t[markers[1]]+2950))[0]
print(len(t),markers,t[0],t[-1],len(ids))
samples=[]
# Left portrait, map and action panel are disjoint and unchanged once the game HUD is composed.
def regions(frame):
    return [frame[y0:y1,x0:x1,:3] for x0,y0,x1,y1 in ((20,18,175,166),(32,1190,225,1370),(666,1300,986,1400))]
target=regions(video[-1])
def diff(frame):return [round(cv2.norm(a,b,cv2.NORM_L1)/a.size,2) for a,b in zip(regions(frame),target)]
diagnostics=[[round(float(t[i]),1),*diff(video[i])] for i in ids]
(dst/'roi.json').write_text(json.dumps(diagnostics))
print('Diff',diagnostics[0],diagnostics[-1],min((r[0] for r in diagnostics if max(r[1:])<16),default=None))
def save(path,img):
    ext=path.suffix
    path.write_bytes(cv2.imencode(ext,img)[1].tobytes())
for j,a in enumerate(range(0,len(ids),40)):
    canvas=np.zeros((8*150,5*256,3),'u1')
    for k,i in enumerate(ids[a:a+40]):
        bgr=video[i,:,:,:3]
        thumb=cv2.resize(bgr,(256,144),interpolation=cv2.INTER_AREA)
        y=k//5*150;x=k%5*256
        canvas[y:y+144,x:x+256]=thumb
        cv2.putText(canvas,f'{t[i]:.0f}',(x+5,y+25),0,.45,(0,216,255))
        name=f'frame-{i:04}.jpg'
        save(dst/name,cv2.resize(bgr,(960,540),interpolation=cv2.INTER_AREA))
        samples.append([round(float(t[i]),1),name])
    save(dst/f'strip{j}.jpg',canvas)
for ms in [0,100,250,500,750,1000,1500,2000]:
    i=int(abs(t-ms).argmin())
    save(dst/f'at{ms}.png',video[i,:,:,:3])
info=dict(total=len(t),markers=markers,first=t[0],ready=t[markers[1]],hud=t[markers[2]],last=t[-1],n=int(sum((t>=0)&(t<=2000))),maxGap=float(np.diff(t[ids]).max()),samples=samples)
(dst/'startup.json').write_text(json.dumps(info,indent=2))
shutil.copyfile(raw/'states.csv',dst/'states.csv')
shutil.copyfile(raw/'living.csv',dst/'living.csv')
print(str(info)[:170])