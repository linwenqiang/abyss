from pathlib import Path
from PIL import Image
import xml.etree.ElementTree as ET,struct,hashlib,json
root=Path(__file__).resolve().parent.parent/'demo0321/Abyss0321'
repo=root/'custom/CustomImportRepo.local'
def dec(buf):
    i=0; out=bytearray()
    def length(n):
        nonlocal i
        if n==15:
            while True:
                m=buf[i];i+=1;n+=m
                if m!=255: break
        return n
    while i<len(buf):
        tag=buf[i];i+=1
        l=length(tag>>4)
        out+=buf[i:i+l]; i+=l
        if i>=len(buf):break
        offset=int.from_bytes(buf[i:i+2],'little');i+=2
        assert offset and offset<=len(out),(offset,i,len(out))
        n=length(tag&15)+4
        out+=(out[-offset:] * (n//offset+1))[:n]
    return bytes(out)
def md5(b):return hashlib.md5(b).hexdigest()
for item in ET.parse(repo/'resource.repository').findall(".//Item[Package='ui']"):
    k=item.findtext('Name')
    g=item.findtext('GUID')
    if not k.isdigit():continue
    png=json.loads((root/'editor_table/editoricon'/f'{k}.json').read_bytes())
    fn=root/'custom/OriginalRes/icon'/(png['name']+'.package')/png['res_name']
    tex=(repo/'Texture'/g[:2]/('{'+g+'}')/'texture').read_bytes()
    im=Image.open(fn).convert('RGBA')
    b=dec(tex[64:])
    print(k,im.size,len(tex),len(b),tex[:64].hex(),flush=True)
    if k=='134240046':
        print('hashes',item.findtext('Annotation/MD5'),png['md5'],md5(fn.read_bytes()),md5(tex),md5(b))
    for mode in ('RGBA','BGRA','ARGB'):
        a=im.tobytes('raw',mode)
        if b==a:print('MATCH',mode);break
        if k=='134240046':print(mode,sum(x!=y for x,y in zip(a,b)),md5(a))
    else:
        print('difference',[(i,b[i:i+4],im.tobytes()[i:i+4]) for i in range(0,len(b),4) if b[i+3]>240][:1])

