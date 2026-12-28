"""Resample private-window capture to the actual 20ms audio block clock."""
from pathlib import Path
import numpy as np, soundfile as sf,sys,subprocess,shutil,json
from collections import Counter
from scipy.signal import welch
d=Path(__file__).resolve().parent
out=d.parents[1]/'outputs/V0.16/验真/9602'
out.mkdir(exist_ok=True,parents=True)
src=d/'private'/sys.argv[1]
assert 'workWindows=0 empty=True closed=True' in (src/'90.session').read_text()
game=src/'AbyssV02_90/maps/EntryMap/script'
marks=[l.split(',') for l in (game/'marks.csv').read_text().splitlines()]
pcm=np.fromfile(game/'live.pcm','<i2')
ticks=np.array([int(t) for t,b,k in marks if k=='pcm'])
frames=np.loadtxt(src/'living.csv',delimiter=',')[:,1]
assert len(ticks)*480==len(pcm) and np.all(np.diff(frames)>=0)
video=np.memmap(src/'living.bgra',dtype='uint8',mode='r').reshape(-1,1440,2560,4)
assert len(video)==len(frames)
line=next(int(b) for t,b,k in marks if k=='line')
start=max(line-60,int(np.searchsorted(ticks,frames[0])))
count=min(597,int((min(frames[-1],ticks[-1])-ticks[start])*.03))
print('video',len(frames),count/30,'dt',np.percentile(np.diff(frames),[50,95,100]),flush=True)
assert 450<=count<=600
track=pcm[start*480:start*480+count*800]
sf.write(out/'preview.wav',track,24000)
sf.write(out/'session.wav',pcm,24000)
for path in [game/'marks.csv',src/'living.csv',src/'90.session',src/'proof.json']:
    shutil.copyfile(path,out/path.name)
shutil.copyfile(game/'.log/lua_player01_test_account1.log',out/'engine.log')
events=[(int(b),k) for t,b,k in marks if k!='pcm']
print(Counter(k for b,k in events),[(round((b-start)/50,2),k) for b,k in events if k in ['warning','line','fan','cut','expose','win']])
target=np.interp(start+np.arange(count)*50/30,np.arange(len(ticks)),ticks)
idx=np.searchsorted(frames,target).clip(1,len(frames)-1)
idx-=target-frames[idx-1]<frames[idx]-target
np.savetxt(out/'sync.csv',np.c_[target,idx,frames[idx]],fmt='%0.2f',delimiter=',',header='pcm_tick,source_frame,image_tick')
print('sync ms',np.percentile(abs(target-frames[idx]),[50,95,100]),flush=True)
cmd=['ffmpeg','-loglevel','error','-y','-f','rawvideo','-pix_fmt','bgra','-video_size','2560x1440','-framerate','30','-i','-','-i',str(out/'preview.wav'),'-c:v','libx264','-threads','6','-preset','veryfast','-crf','17','-pix_fmt','yuv420p','-c:a','aac','-ar','48000','-b:a','192k','-movflags','+faststart',str(out/'9602_av_preview.mp4')]
with subprocess.Popen(cmd,stdin=subprocess.PIPE) as proc:
    for i in idx:proc.stdin.write(video[i])
    proc.stdin.close()
    assert proc.wait()==0
for f in ['session.wav','preview.wav','9602_av_preview.mp4']:
    data=subprocess.run(['ffmpeg','-hide_banner','-i',str(out/f),'-vn','-af','loudnorm=print_format=json','-f','null','-'],capture_output=True).stderr.decode('utf8','replace')
    m=json.loads(data[data.rindex('{'):data.rindex('}')+1])
    print(f,m['input_i'],m['input_tp'])
    assert float(m['input_tp'])<-1
    if f.endswith('.wav'):
        a,r=sf.read(out/f);freq,p=welch(a,r,nperseg=4096)
        print('peak',abs(a).max(),'clipped',sum(abs(a)>=.999),'centroid',np.dot(freq,p)/p.sum())

