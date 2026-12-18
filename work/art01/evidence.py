from pathlib import Path
import hashlib,shutil,subprocess,json
import numpy as np
from PIL import Image
root=Path(__file__).resolve().parent
src=Path(r'E:\y3\games\2.0\game\LocalData\mcp_screenshots')
out=root.parents[1]/'outputs/美术/V0.1/Demo-Art-01'
prefix='aby_art01_286077_'
def sha(f):return hashlib.sha256(f.read_bytes()).hexdigest()
def image_metrics(f):
    with Image.open(f) as im:
        a=np.array(im.convert('RGB'),dtype=np.float32)
        rgb=a.mean(axis=(0,1))
        return [round(float(v),2) for v in rgb],im.size
def update():
    logs=root/'qa2'
    log=(logs/'session.log').read_text('utf8')
    assert 'closed=True' in log and 'released=True' in log
    art=(logs/'Art01.txt').read_text('utf8',errors='replace')
    clean=[s for s in art.splitlines() if '[Art01]' in s]
    assert clean and 'ARCHIVE_COMPLETE' in clean[-1]
    print('timing',len(clean),'errors',[s for s in clean if 'ERROR' in s][:2])
    (out/'实测记录.txt').write_text(log+'\n'+'\n'.join(clean)+'\n',encoding='utf8')
    target=out/'原帧'
    target.mkdir(exist_ok=True)
    files={}
    for name in ('A','B','C_low','C_high','D_low','D_high','wide','pan','near','return'):
        f=src/(prefix+name+'.png')
        if not f.is_file():
            print('missing',name);continue
        d=target/(name+'.png')
        shutil.copyfile(f,d)
        assert sha(d)==sha(f)
        files[f.name]=sha(f)
        print(name,*image_metrics(f))
    live=sorted(src.glob(prefix+'live???.png'))
    ids=[int(f.stem[-3:]) for f in live]
    assert ids[0]==1 and ids[-1]<=96
    for f in live:
        files[f.name]=sha(f)
    (out/'原始文件校验.json').write_text(json.dumps(files,indent=2),encoding='utf8')
    print('total',len(files),'unique',len(set(files.values())))
    assert len(live)==28 and len(set(files.values()))==38
    assert len(set(files[f.name] for f in live))>2
    mp4=out/'Art01-Y3实录.mp4'
    # Hold each real sample until the next recorded timer slot. No interpolation.
    with subprocess.Popen(['ffmpeg','-v','error','-y','-f','image2pipe','-framerate','12','-vcodec','png','-i','pipe:0','-c:v','libx264','-preset','fast','-crf','14','-pix_fmt','yuv420p','-movflags','+faststart',str(mp4)],stdin=subprocess.PIPE) as proc:
        for f,i,j in zip(live,ids,ids[1:]+[97]):
            proc.stdin.write(f.read_bytes()*(j-i))
        proc.stdin.close()
        assert proc.wait()==0
    subprocess.run(['ffmpeg','-v','error','-xerror','-i',str(mp4),'-f','null','-'],check=True)
    subprocess.run(['ffprobe','-v','error','-show_entries','stream=width,height,nb_frames,duration','-of','default=nw=1',str(mp4)],check=True)
if __name__=='__main__':update()
