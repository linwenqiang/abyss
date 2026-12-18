"""Probe a mapped window only on a new, non-input Win32 desktop."""
import ctypes as ct
from ctypes import wintypes as wt
import sys, uuid, time, tempfile, shutil
from pathlib import Path

def run():
    u=ct.WinDLL('user32',use_last_error=True)
    create=u.CreateDesktopW
    create.argtypes=[wt.LPCWSTR,wt.LPCWSTR,ct.c_void_p,wt.DWORD,wt.DWORD,ct.c_void_p]
    create.restype=wt.HANDLE
    d=create('board-test-'+uuid.uuid4().hex,None,None,0,0x83,None)
    if not d or not u.SetThreadDesktop(wt.HANDLE(d)):
        raise ct.WinError(ct.get_last_error())
    here=Path(__file__).parent
    sys.path.insert(0,str(here))
    import board as b
    from statistics import median
    with tempfile.TemporaryDirectory(dir=here) as td:
        shutil.copy(here/'qa051/layout.json',Path(td)/'board-studio.json')
        shutil.copy(here/'qa051/tune.json',Path(td)/'board-tuning.json')
        r=b.tk.Tk();r.withdraw()
        a=b.Board(r,Path(td))
        try:
            r.overrideredirect(True)
            r.geometry('2560x1369+0+0')
            r.deiconify();r.update()
            assert a.surface and a.cv.winfo_ismapped()
            hwnd=a.surface.hwnd
            send=u.SendMessageW
            send.argtypes=[wt.HWND,wt.UINT,wt.WPARAM,wt.LPARAM]
            send.restype=ct.c_ssize_t
            hit=send(hwnd,0x84,0,(529<<16)+2059)
            assert hit==-1
            print('mapped',a.width,a.height,'hit',hit,flush=True)
            pos=(a.cv.winfo_rootx()+2059)+((a.cv.winfo_rooty()+529)<<16)
            initial=a.z
            log=[]
            present=a.present
            def timed(f):
                present(f)
                log.append((time.perf_counter(),a.z))
            a.present=timed
            def roll():
                send(hwnd,0x20a,120<<16,pos)
            start=time.perf_counter()
            for i in range(7):r.after(i*22,roll)
            while time.perf_counter()-start<.85:
                r.update()
                time.sleep(.0005)
            diffs=[round(1000*(n[0]-p[0]),1) for p,n in zip(log,log[1:]) if p[1]!=n[1]]
            print('wheel',initial,a.z,'intervals ms',diffs,flush=True)
            assert abs(a.z-initial*1.04**(7*1.45))<1e-6
            print('median ms',median(diffs))
            r.geometry('1161x748+0+0');r.update()
            assert a.surface.size==(1161,748)
            a.command('tuning');r.update()
            assert a.tune.window.winfo_ismapped()
            cam=a.camera()
            times=[]
            for ms in (0,40,280):
                a.tune._variables['smooth'].set(ms)
                r.update()
                assert a.tune.smooth==ms
                a.cancel_detail()
                a.z,a.ox,a.oy=cam
                log.clear()
                start=time.perf_counter()
                send(hwnd,0x20a,120<<16,(350<<16)+620)
                while time.perf_counter()-start<.6:
                    r.update()
                    time.sleep(.001)
                assert abs(a.z-cam[0]*1.04**1.45)<1e-6
                elapsed=next(t for t,z in log if abs(z-a.z)<1e-9)-start
                times.append(elapsed)
                print('F8',ms,len(log),'paints, target ms',round(elapsed*1000))
            assert times[0]<times[1]<times[2]
            a.command('tuning');r.update()
            assert a.surface.hwnd==hwnd
        finally:
            a.close()
        import surface
        assert not surface._surfaces
        print('PASS redraw resize F8 and cleanup')
if __name__=='__main__':run()
