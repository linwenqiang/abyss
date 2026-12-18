from evidence import src,out,prefix,Image,np
from math import degrees
# Pixel values in the original PNGs, no output image processing.
def read(f):
    with Image.open(f) as im:
        arr=np.asarray(im.convert('RGB'))
        h,w=arr.shape[:2]
        regions=[]
        for x,y in [(1135,432),(906,620),(977,494),(325,277)]:
            a,b,c,d=round((x-40)*w/1920),round((y-40)*h/1057),round((x+40)*w/1920),round((y+40)*h/1057)
            regions.append(arr[b:d,a:c,:].mean(axis=(0,1)))
        return np.array(regions)
print('pitch',degrees(.9176476342))
for t in ['A','B','C_low','C_high','D_low','D_high']:
    print(t,read(src/(prefix+t+'.png')).round().astype(int).tolist())
rows=[]
for f in sorted(src.glob(prefix+'live???.png')):
    v=read(f)
    rows.append([int(f.stem[-3:]),v[0,2],v[1,0],v[2,2],v[3,2]])
print(np.round(rows).astype(int).tolist())
np.savetxt(out/'采样.csv',rows,fmt=['%d']+['%.2f']*4,delimiter=',',header='slot,cold_B,warm_R,hero_B,control_B',comments='')
