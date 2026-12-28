"""Inspect every adjacent pair in a 2K private-desktop recording and render a silent 10s clip."""
from pathlib import Path
import sys,subprocess
import numpy as np
import cv2 as cv
cv.setNumThreads(2)
out=Path('../../outputs/V0.17/验真/9702')
def folder(tag):
    return Path(Path(f'c{tag}.log').read_text('utf16').splitlines()[0])
def movie(tag):
    root=folder(tag)
    shots=np.memmap(root/'living.bgra',dtype='u1',mode='r').reshape(-1,1440,2560,4)
    t=np.loadtxt(root/'living.csv',delimiter=',')[:,1]
    assert len(shots)==len(t) and t[-1]>10000 and np.all(np.diff(t)>0)
    return shots,t
def encode(tag,name):
    shots,t=movie(tag)
    args=['ffmpeg','-loglevel','error','-y','-f','rawvideo','-pix_fmt','bgra','-s','2560x1440','-r','30','-i','-',
          '-an','-c:v','libx264','-threads','4','-preset','veryfast','-crf','16','-pix_fmt','yuv420p','-movflags','+faststart',str(out/(name+'.mp4'))]
    with subprocess.Popen(args,stdin=subprocess.PIPE) as proc:
        for i in range(300):
            proc.stdin.write(shots[np.abs(t-i*1000/30).argmin()])
        proc.stdin.close()
        assert proc.wait()==0
def scan(tag,name):
    shots,t=movie(tag)
    scores=[]
    prev=None
    for i,raw in enumerate(shots):
        a=cv.resize(raw,(640,360),interpolation=cv.INTER_AREA)[:,:,:3].copy()
        if prev is not None:
            def gray(x):return cv.cvtColor(x,cv.COLOR_BGR2GRAY).astype('float32')
            (dx,dy),q=cv.phaseCorrelate(gray(prev[45:286,20:620]),gray(a[45:286,20:620]))
            if abs(dx)>60 or abs(dy)>10:dx,dy=0,0
            b=cv.warpAffine(prev,np.float32([[1,0,dx],[0,1,dy]]),(640,360))
            diff=cv.absdiff(b,a)[45:286,85:555]
            # Permit 3 thumbnail pixels of parallax. Exclude only fixed UI and the incoming strip.
            kernel=np.ones((7,7),'u1')
            residual=cv.max(cv.subtract(a,cv.dilate(b,kernel)),cv.subtract(cv.erode(b,kernel),a)).max(2)
            residual[:60,:52]=0
            residual[:22,210:430]=0
            residual[258:,:85]=0
            residual[267:,145:]=0
            residual[217:,529:]=0
            padding=int(abs(dx))+4
            residual[:,:padding]=0
            residual[:,-padding:]=0
            mask=cv.morphologyEx((residual>28).astype('u1'),cv.MORPH_CLOSE,np.ones((4,4),'u1'))
            cc=cv.connectedComponentsWithStats(mask)[2][1:]
            box=max(cc,key=lambda r:r[4],default=[0]*5)
            scores.append((i,t[i],dx,dy,q,diff.mean(),(diff.max(2)>55).mean(),*box))
        prev=a
    np.savetxt(out/(name+'.csv'),scores,delimiter=',',header='index,ms,dx,dy,confidence,mean,ratio55,x,y,w,h,area',fmt='%.7f')
    print(name,len(shots),max(r[6] for r in scores),[(r[0],*map(int,r[7:])) for r in sorted(scores,key=lambda s:-s[-1])[:6]],flush=True)
    for ix in {max(scores,key=lambda s:s[j])[0] for j in (6,-1)}:
        cv.imencode('.jpg',np.vstack([cv.resize(shots[k],(960,540))[:,:,:3] for k in (ix-1,ix)]))[1].tofile(out/f'{name}-{ix}.jpg')
if __name__=='__main__':
    pan,air=map(int,sys.argv[2:4])
    if sys.argv[1]=='scan':
        scan(9721,'before')
        scan(pan,'after')
    else:
        encode(pan,'pan')
        encode(air,'air')
