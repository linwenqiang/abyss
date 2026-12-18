"""Windows-only transient blit, with the Tk canvas retaining the final image."""
import sys
import ctypes as ct
from ctypes import wintypes as wt

if sys.platform == 'win32':
    user=ct.WinDLL('user32')
    gdi=ct.WinDLL('gdi32')
    def signature(func,ret,*args):
        func.argtypes=args
        func.restype=ret
        return func
    get_dc=signature(user.GetDC,wt.HDC,wt.HWND)
    release=signature(user.ReleaseDC,ct.c_int,wt.HWND,wt.HDC)
    blit=signature(gdi.SetDIBitsToDevice,ct.c_int,wt.HDC,ct.c_int,ct.c_int,
                   wt.DWORD,wt.DWORD,ct.c_int,ct.c_int,wt.UINT,wt.UINT,
                   ct.c_void_p,ct.c_void_p,wt.UINT)
    class Header(ct.Structure):
        _fields_=[('size',wt.DWORD),('width',wt.LONG),('height',wt.LONG),
                  ('planes',wt.WORD),('bits',wt.WORD),('compression',wt.DWORD),
                  ('bytes',wt.DWORD),('xppm',wt.LONG),('yppm',wt.LONG),
                  ('colors',wt.DWORD),('important',wt.DWORD)]

def put(dc,frame):
    w,h=frame.size
    header=Header(ct.sizeof(Header),w,-h,1,32)
    return blit(dc,0,0,w,h,0,0,0,h,frame.tobytes('raw','BGRX'),ct.byref(header),0)==h

def present(canvas,frame):
    if sys.platform!='win32' or not canvas.winfo_ismapped():return False
    hwnd=canvas.winfo_id()
    dc=get_dc(hwnd)
    if not dc:return False
    try:return put(dc,frame)
    finally:release(hwnd,dc)

