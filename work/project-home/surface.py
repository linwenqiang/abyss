"""Retained Win32 child for the board. Tk still owns input, layout and timing."""
import ctypes as C
from ctypes import wintypes as W
from PIL import ImageWin
from fast_present import signature, user

# No Python pointers in window data: keep owners alive only until WM_NCDESTROY.
_surfaces = {}
_proc_type = C.WINFUNCTYPE(C.c_ssize_t, W.HWND, W.UINT, W.WPARAM, W.LPARAM)
_class = 'AbyssBoardSurface_' + str(id(_surfaces))


class _Paint(C.Structure):
    _fields_ = [('dc', W.HDC), ('erase', W.BOOL), ('rect', W.RECT),
                ('restore', W.BOOL), ('update', W.BOOL), ('reserved', W.BYTE*32)]


class _Class(C.Structure):
    _fields_ = [('style', W.UINT), ('proc', _proc_type), ('cls', C.c_int),
                ('win', C.c_int), ('instance', W.HINSTANCE), ('icon', W.HICON),
                ('cursor', W.HANDLE), ('brush', W.HBRUSH), ('menu', W.LPCWSTR),
                ('name', W.LPCWSTR)]


_default = signature(user.DefWindowProcW, C.c_ssize_t, W.HWND, W.UINT, W.WPARAM, W.LPARAM)
_begin = signature(user.BeginPaint, W.HDC, W.HWND, C.POINTER(_Paint))
_end = signature(user.EndPaint, W.BOOL, W.HWND, C.POINTER(_Paint))
_create = signature(user.CreateWindowExW, W.HWND, W.DWORD, W.LPCWSTR, W.LPCWSTR,
                    W.DWORD, C.c_int, C.c_int, C.c_int, C.c_int, W.HWND,
                    W.HMENU, W.HINSTANCE, C.c_void_p)
_destroy = signature(user.DestroyWindow, W.BOOL, W.HWND)
_move = signature(user.MoveWindow, W.BOOL, W.HWND, C.c_int, C.c_int,
                  C.c_int, C.c_int, W.BOOL)
_redraw = signature(user.RedrawWindow, W.BOOL, W.HWND, C.c_void_p, W.HANDLE, W.UINT)
_instance = signature(C.WinDLL('kernel32').GetModuleHandleW, W.HMODULE, W.LPCWSTR)(None)


@_proc_type
def _window(hwnd, msg, wp, lp):
    if msg == 0x84:  # HTTRANSPARENT: mouse events target the Tk canvas underneath
        return -1
    if msg == 0x14:
        return 1
    if msg == 0x82:
        _surfaces.pop(hwnd, None)
    surface = _surfaces.get(hwnd)
    if surface and msg in (0x0F, 0x318):  # WM_PAINT / WM_PRINTCLIENT
        paint = _Paint()
        dc = wp if msg == 0x318 else _begin(hwnd, C.byref(paint))
        try:
            if dc:
                surface.dib.draw(dc, (0, 0, *surface.size))
        except Exception:
            surface.failed = True
        finally:
            if msg == 0x0F:
                _end(hwnd, C.byref(paint))
        return 0
    return _default(hwnd, msg, wp, lp)


_atom = signature(user.RegisterClassW, W.ATOM, C.POINTER(_Class))(
    C.byref(_Class(proc=_window, instance=_instance, name=_class)))


class Surface:
    failed = False
    size = None

    def __init__(self, canvas):
        self.hwnd = _create(0, _class, None, 0x50000000, 0, 0, 0, 0,
                            canvas.winfo_id(), None, _instance, None)
        if not self.hwnd:
            raise OSError('Cannot create board surface')
        _surfaces[self.hwnd] = self

    def show(self, frame):
        resize = self.size != frame.size
        if resize:
            self.dib = ImageWin.Dib('RGB', frame.size)
            self.size = frame.size
        self.dib.paste(frame)
        if resize and not _move(self.hwnd, 0, 0, *self.size, False):
            raise OSError('Cannot resize board surface')
        # Paint now from the same retained bitmap used on later exposes.
        if not _redraw(self.hwnd, None, None, 0x105) or self.failed:
            raise OSError('Cannot repaint board surface')

    def close(self):
        if _surfaces.get(self.hwnd) is self:
            _destroy(self.hwnd)

