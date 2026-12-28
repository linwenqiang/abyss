"""Read only the isolated Y3 PID on the default render device. Requires pycaw."""
import sys, re, json, time
from pathlib import Path
sys.path.insert(0,str(Path('private/audio_probe').resolve()))
from pycaw.utils import AudioUtilities
from pycaw.api.endpointvolume import IAudioMeterInformation

def observe(folder, process):
    session=folder/'90.session'
    deadline=time.monotonic()+60
    data=[]
    while process.poll() is None and time.monotonic()<deadline:
        if session.exists():
            body=session.read_text('utf8')
            match=re.search(r'pid=(\d+) input=internal-scene-only',body)
            if match and 'closed=True' not in body:
                pid=int(match[1])
                target=AudioUtilities.GetProcessSession(pid)
                data.append(dict(time=time.time(),pid=pid,found=bool(target),
                    state=target.State if target else None,
                    peak=target._ctl.QueryInterface(IAudioMeterInformation).GetPeakValue() if target else None))
        time.sleep(.075)
    (folder/'meter.json').write_text(json.dumps(data,indent=2))
    print('meter',len(data),sum(i['found'] for i in data),max([i['peak'] or 0 for i in data] or [0]))
