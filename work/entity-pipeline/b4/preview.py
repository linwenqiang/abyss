"""Match window samples by monotonic timestamps. No synthetic motion or alternate audio."""
import csv,sys,subprocess
from pathlib import Path
from PIL import Image
run=Path(sys.argv[1])
out=run.parent/'验真/9501'
out.mkdir(exist_ok=True,parents=True)
rows=[list(map(int,r)) for r in csv.reader((run/'window.csv').read_text().splitlines())]
start=next(r[2] for r in rows if r[1]==1)-1000
assert rows[0][2]<=start and rows[-1][2]>=start+9000
movie=out/'bonewhale_preview.mp4'
proc=subprocess.Popen(['ffmpeg','-loglevel','error','-y','-f','rawvideo','-pixel_format','rgb24',
    '-video_size','2560x1440','-framerate','24','-i','-','-an','-pix_fmt','yuv420p','-vcodec','libx264',
    '-threads','4','-preset','veryfast','-crf','16','-movflags','+faststart',movie],stdin=subprocess.PIPE)
indices=[]
for frame in range(216):
    i,_,ms,w,h=min(rows,key=lambda r:abs(r[2]-start-frame*1000/24))
    if not indices or indices[-1]!=i:
        path,=run.glob(f'p{i:03}.*')
        with Image.open(path) as im:
            assert im.size==(w,h)==(2560,1440)
            pixels=im.convert('RGB').tobytes()
    indices.append(i)
    proc.stdin.write(pixels)
proc.stdin.close()
assert proc.wait()==0
print('9s, unique samples:',len(set(indices)))
