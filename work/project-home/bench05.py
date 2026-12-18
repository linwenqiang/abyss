"""Hidden Tk: measure motion path including PhotoImage transfer, excluding compositor."""
import sys,tempfile,statistics as st,math
from pathlib import Path
from time import perf_counter
sys.path.insert(0,str(Path(__file__).resolve().parent))
import board as b

from unittest.mock import patch
from contextlib import contextmanager
import fast_present as fp

@contextmanager
def memory_display(w,h):
    # Exercise the same GDI call against a private 32-bit bitmap, never the desktop.
    from ctypes import c_int,c_void_p,byref,string_at
    sig,g=fp.signature,fp.gdi
    dc=sig(g.CreateCompatibleDC,c_void_p,c_void_p)(None)
    pixels=c_void_p()
    header=fp.Header(fp.ct.sizeof(fp.Header),w,-h,1,32)
    bmp=sig(g.CreateDIBSection,c_void_p,c_void_p,c_void_p,c_int,c_void_p,c_void_p,c_int)(
        dc,byref(header),0,byref(pixels),None,0)
    select=sig(g.SelectObject,c_void_p,c_void_p,c_void_p)
    assert dc and bmp and pixels.value
    old=select(dc,bmp)
    try:
        def post(canvas,frame):
            assert fp.put(dc,frame)
            return True
        image=b.Image.new('RGB',(w,h),'#0c7abc')
        image.putpixel((10,0),(1,2,3))
        post(None,image);g.GdiFlush()
        assert string_at(pixels.value+40,3)==bytes((3,2,1))
        assert string_at(pixels.value+w*h*4-4,3)==bytes((188,122,12))
        with patch.object(fp,'present',post):
            yield
    finally:
        select(dc,old)
        sig(g.DeleteObject,c_int,c_void_p)(bmp)
        sig(g.DeleteDC,c_int,c_void_p)(dc)

def run(a,n):
    if n:
        base=next(c for c in a.cs if c.get('path') and c['style']=='picture')
        cols=round(math.sqrt(n*1.7))
        a.project=[dict(base,key='dummy-'+str(i),x=i%cols*400,y=i//cols*300,w=352,h=240,
                        caption='稿件',path=None,blank='占位') for i in range(n)]
        a.sync()
    a.overview()
    if not n:a.paint()
    a.quick=True
    start=a.camera()
    x,y=a.center(next(c for c in a.cs if 'tower-preview' in c['key'])) if not n else (a.width/2,a.height/2)
    for mode in ('zoom','pan'):
        samples=[]
        for i in range(48):
            t=perf_counter()
            if mode=='zoom':
                a.z=min(2.8,start[0]*(1.15**(min(i,48-i)*9/24)))
                a.ox=x-(x-start[1])*a.z/start[0];a.oy=y-(y-start[2])*a.z/start[0]
            else:a.ox+=3
            a.paint()
            samples.append((perf_counter()-t)*1000)
        print(a.width,len(a.cs),mode,'ms median/95/max',*[round(v,2) for v in (st.median(samples),sorted(samples)[45],max(samples))],flush=True)

if __name__=='__main__':
    with tempfile.TemporaryDirectory(dir=b.BASE) as tmp:
        for wh,n in [((1440,900),0),((2560,1369),0),((2560,1369),350),((2560,1369),1000)]:
            r=b.tk.Tk();r.withdraw()
            a=b.Board(r,Path(tmp),size=wh)
            with memory_display(*wh):run(a,n)
            a.close()

