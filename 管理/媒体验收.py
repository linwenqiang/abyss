from pathlib import Path
import subprocess
from PIL import Image
root=Path(__file__).resolve().parents[1]
images=movies=0
for folder in [root/'outputs/美术',root/'历史/会话资料',root/'outputs']:
    for p in (folder.glob('*') if folder.name=='outputs' else folder.rglob('*')):
        if p.suffix.lower() in ('.png','.jpg','.jpeg','.webp','.gif','.bmp'):
            with Image.open(p) as im:im.load()
            images+=1
        elif p.suffix.lower() in ('.mp4','.mov','.webm','.mkv'):
            subprocess.run(['ffmpeg','-nostdin','-loglevel','error','-xerror','-i',p,'-f','null','-'],check=True)
            movies+=1
print('PASS images',images,'movies',movies)
