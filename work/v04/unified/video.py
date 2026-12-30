"""Nearest actual private-window sample on a 30 Hz output clock. No frame synthesis."""
from pathlib import Path
import subprocess,sys,json
import numpy as np
from PIL import Image
here=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(here))
from private_run import evidence_path
out=here.parents[1]/'outputs/V0.20/验真/10001'
for v in sys.argv[1:]:
    d=out/v
    raw=evidence_path((d/'fusion.txt').read_text())
    t=np.loadtxt(raw/'living.csv',delimiter=',')[:,1]
    assert t[-1]>=16950 and np.diff(t).min()>0
    data=np.memmap(raw/'living.bgra',mode='r',dtype='u1').reshape(-1,1440,2560,4)
    assert len(data)==len(t)
    indices=np.argmin(abs(t[:,None]-np.arange(510)[None,:]*1000/30),axis=0)
    dest=out/'roam_unified.mp4'
    panel=Image.new('RGB',(1200,675))
    for j,i in enumerate(indices[np.linspace(0,509,9).astype(int)]):
        panel.paste(Image.fromarray(data[i,:,:,:3][:,:,::-1]).resize((400,225)),(j%3*400,j//3*225))
    panel.save(d/'story.jpg',quality=95)
    cmd=['ffmpeg','-hide_banner','-loglevel','error','-y','-f','rawvideo','-pixel_format','bgra','-video_size','2560x1440','-framerate','30','-i','pipe:0','-an','-c:v','libx264','-threads','5','-preset','veryfast','-crf','17','-pix_fmt','yuv420p','-movflags','+faststart',dest]
    with subprocess.Popen(cmd,stdin=subprocess.PIPE) as process:
        for i in indices:process.stdin.write(data[i])
        process.stdin.close()
        assert process.wait()==0
    fmt=json.loads(subprocess.check_output(['ffprobe','-v','error','-show_streams','-of','json',dest]))
    stream,=fmt['streams']
    assert (stream['width'],stream['height'],stream['codec_name'],float(stream['duration']))==(2560,1440,'h264',17)
    assert stream['avg_frame_rate']=='30/1' and int(stream['nb_frames'])==510
    summary=dict(samples=len(t),distinctSamples=len(set(indices)),p95SampleMs=float(np.percentile(np.diff(t),95)),maxGapMs=float(np.diff(t).max()),stream=stream)
    (d/'video.json').write_text(json.dumps(summary,indent=2))
    print(v,len(t),summary['distinctSamples'],summary['p95SampleMs'],flush=True)
