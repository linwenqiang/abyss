from run import *
from fusion_assets import cache
import numpy as np
from PIL import Image
import cv2 as cv
cv.setNumThreads(1)
def edges():
    import field_assets
    tiles={}
    width=512 if 'r4' in sys.argv else 1024
    span=width*360//1024
    for x in range(5):
        for y in range(5):
            for slot in 'dnm':
                t=np.asarray(field_assets.chunks.texture('Distant'+str(5*x+y),slot))
                assert t.shape==(width,width,4)
                if x:assert np.array_equal(tiles[x-1,y,slot][:,span:],t[:,:width-span])
                if y:assert np.array_equal(tiles[x,y-1,slot][:width-span],t[span:])
                tiles[x,y,slot]=t
    stats=read(report/'seams.json')
    stats.pop('subtile',None)
    print('PASS 40 overlaps x 3 slots')
    (report/'seams.json').write_text(json.dumps(stats,indent=2))
def green(rev):
    folder=report/rev
    raw=here/'private'/(folder/'fusion.txt').read_text()
    frames=np.memmap(raw/'living.bgra',dtype='u1',mode='r').reshape((-1,1440,2560,4))
    def count(a):
        hsv=cv.cvtColor(a,cv.COLOR_BGR2HSV)
        grass=cv.inRange(hsv,(40,95,35),(53,210,108))
        grass[:44,:40]=0
        grass[170:]=0
        return int(np.count_nonzero(cv.morphologyEx(grass,cv.MORPH_OPEN,np.ones((4,4),'u1'))))
    test=[count(np.ascontiguousarray(a[::6,::6,:3])) for a in frames]
    still=[count(np.asarray(Image.open(folder/f'fusion-e{j}.png').convert('RGB'))[::6,::6,::-1]) for j in range(1,30)]
    summary=dict(frames=len(test),bad=sum(n>0 for n in test),worst=max(test),frame=int(np.argmax(test)),still=still)
    print(rev,summary)
    (folder/'coverage.json').write_text(json.dumps(summary,indent=2))
    if max(test)>0:Image.fromarray(cv.resize(frames[np.argmax(test)],(768,432))[:,:,2::-1]).save(folder/'worst.jpg')
if __name__=='__main__':
    for arg in sys.argv[1:]:
        if arg=='edges':edges()
        else:green(arg)