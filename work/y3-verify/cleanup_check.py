"""Read-only check of our own recorded desktop names, client IDs and screenshot prefixes."""
import ctypes
from ctypes import wintypes as w
import json
from pathlib import Path
import re
import subprocess

from run import RUNS, SCREENS, VISION, need, save, sha


def desktop_names():
    user32=ctypes.WinDLL('user32',use_last_error=True)
    user32.GetProcessWindowStation.restype=w.HANDLE
    callback=ctypes.WINFUNCTYPE(w.BOOL,w.LPWSTR,w.LPARAM)
    user32.EnumDesktopsW.argtypes=[w.HANDLE,callback,w.LPARAM]
    names=set()
    def record(name,_):
        names.add(name)
        return True
    need(user32.EnumDesktopsW(user32.GetProcessWindowStation(),callback(record),0),'desktop enumeration failed')
    return names


def created_after(pid,closed_at):
    """Windows can reuse a PID after our Job is already empty."""
    kernel=ctypes.WinDLL('kernel32',use_last_error=True)
    kernel.OpenProcess.argtypes=[w.DWORD,w.BOOL,w.DWORD]
    kernel.OpenProcess.restype=w.HANDLE
    kernel.GetProcessTimes.argtypes=[w.HANDLE]+[ctypes.POINTER(w.FILETIME)]*4
    kernel.CloseHandle.argtypes=[w.HANDLE]
    handle=kernel.OpenProcess(0x1000,False,int(pid))  # QUERY_LIMITED_INFORMATION only
    need(handle,'cannot check PID creation time, repeat the audit')
    try:
        times=[w.FILETIME() for _ in range(4)]
        need(kernel.GetProcessTimes(handle,*[ctypes.byref(v) for v in times]),'creation time unavailable')
        start=((times[0].dwHighDateTime<<32)|times[0].dwLowDateTime)-116444736000000000
        return start*100>closed_at
    finally:
        kernel.CloseHandle(handle)


def check():
    guard=(VISION/'Private30.cs').read_text('utf8')
    game=Path(re.search(r'const string Game=@"([^"]+)"',guard)[1])
    digest=re.search(r'GameHash\s*=\s*"([A-Fa-f\d]{64})"',guard)[1]
    need(sha(game)==digest.lower(),'unrecognized client')
    live=desktop_names()
    process_list=subprocess.check_output(['tasklist.exe','/FI','IMAGENAME eq Game_x64h.exe','/FO','CSV','/NH'],
                                         creationflags=subprocess.CREATE_NO_WINDOW)
    clients=set(re.findall(rb'"game_x64h.exe","(\d+)"',process_list.lower()))
    need(SCREENS.is_dir(),'Y3 screenshot directory unavailable')
    found=[]
    recycled=0
    sessions=list(RUNS.glob('p0_*/90.session'))
    need(sessions,'no real sessions')
    for f in sessions:
        text=f.read_text('utf8')
        name=re.search(r'\bPRIVATE (Abyss30_[\da-f]{32}) ',text)
        pid=re.search(r'\bpid=(\d+) ',text)
        need(name and pid,'incomplete session '+f.parent.name)
        need(name[1] not in live,'desktop still present '+f.parent.name)
        if pid[1].encode() in clients:
            need(created_after(pid[1],f.stat().st_mtime_ns),'client identity unresolved '+f.parent.name)
            recycled+=1
        need('workWindows=0 empty=True closed=True' in text,'cleanup not proven '+f.parent.name)
        tag=f.parent.name
        need(not list(SCREENS.glob('y3rd_'+tag[3:]+'_*.png')),'uncollected engine screenshots '+tag)
        found.append(tag)
    return dict(sessions=len(found),work_windows=0,remaining_game_pids=0,remaining_desktops=0,
                leftover_engine_png=0,reused_pids=recycled,game_sha256=digest.lower(),tags=sorted(found))


if __name__=='__main__':
    report=check()
    save(RUNS/'cleanup.json',report)
    print(json.dumps(report))
