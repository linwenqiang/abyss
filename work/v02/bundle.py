"""Package the approved PNGs as Y3 local UI textures and register the live UI masks."""
from pathlib import Path
import json,struct,hashlib,uuid,ast,xml.etree.ElementTree as ET
import zstandard,msgpack
from PIL import Image
import subprocess,sys,shutil
from ui_assets import W,ART,icons,files,parts
sys.path.insert(0,str(W.parent/'demo0322/audit'))
import check
base=W.parent/'v01_arch/stage/Y3-Abyss-V01/AbyssV01'
root=W/'stage/AbyssV02'
mp=root/'maps/EntryMap'
def load(p):return json.loads(p.read_bytes())
def dump(p,x):p.write_text(json.dumps(x,ensure_ascii=False,indent=4),encoding='utf8')
def guid(key):return str(uuid.uuid5(uuid.NAMESPACE_URL,'abyss.local/v02/'+key))
def md5(b):return hashlib.md5(b).hexdigest()
def texture(im):
    # Literal-only LZ4 block in the same ZZZ4 envelope as the project's UI sources.
    x,y=im.size
    raw=im.tobytes('raw','RGBA')
    n,r=divmod(len(raw)-15,255)
    assert n>=0
    payload=b'\xf0'+b'\xff'*n+bytes([r])+raw
    header=bytearray(bytes.fromhex('02020201010301000c000301')+bytes(52))
    struct.pack_into('<HH',header,12,x,y)
    struct.pack_into('<IIIHHHHI4sI',header,32,len(payload)+32,0x10301,len(payload)+24,x,y,0,x*4,len(raw),b'ZZZ4',len(raw))
    return bytes(header)+payload


def source(name):
    if name.startswith('tower'):
        part=parts[int(name[5:])]
        folder=ART.parent/'31-射击塔送审01/分层'
        return folder/(part+'.png')
    if name=='white':return root.parent/'white.png'
    return ART/'png'/(name+'.png')

def register(ids, *, root=root, base=base, paths=None, prefix='aby30_'):
    mp=root/'maps/EntryMap'
    if paths is None:
        Image.new('RGBA',(2,2),'white').save(source('white'))
        paths=[source(name) for name in ids]
    assert len(paths)==len(ids)==len(set(ids.values()))
    ext='custom/CustomImportRepo.local'
    repo=root/ext
    xml=(base/ext/'resource.repository').read_text(encoding='utf8')
    idx=load(base/'editor_table/resicon.json')
    deps=load(base/'maps/EntryMap/cloudresdependence.json')
    old=set(deps['editor_icon']['items'])
    assert not old.intersection(ids.values())
    entries=[]
    for stem,p in zip(ids,paths):
        k=ids[stem]; im=Image.open(p).convert("RGBA")
        assert im.mode=='RGBA'
        blob=p.read_bytes()
        path=f'ui/{k}';name=prefix+stem;fn=name+'.png'
        g=guid(name+md5(blob)); folder=repo/'Texture'/g[:2]/('{'+g+'}')
        folder.mkdir(parents=True,exist_ok=True)
        stamp=int(p.stat().st_mtime)
        meta=f'<Item><Type>Texture</Type><Flags>256</Flags><GUID>{g}</GUID><Package>ui</Package><Class>Texture2D</Class><Name>{k}</Name><Annotation><SourcePath>temp.png</SourcePath><CreationTime>{stamp}</CreationTime><MD5>{md5(blob)}</MD5></Annotation></Item>'
        entries.append(meta)
        (folder/'resource.meta').write_bytes(meta.encode())
        (folder/'texture').write_bytes(texture(im))
        original=root/'custom/OriginalRes/icon'/(name+'.package');original.mkdir(parents=True,exist_ok=True)
        (original/fn).write_bytes(blob)
        dump(original/'meta.json',dict(id=k,md5_file_list=[fn],modification_time=float(stamp*2),ori_res_type='ori',res_type='icon',source_path=fn,version=1))
        idx[path]=dict(default_editor_id=k,describe='',key=path,name=name,path=path,uid='res_icon_'+path)
        dump(root/f'editor_table/editoricon/{k}.json',dict(custom_editor_type='custom_editor_icon',describe='',has_upload=False,key=k,md5=md5(blob),name=name,path=path,res_name=fn,size=f'{im.width}X{im.height}',sub_type='icon',uid=str(k),url='',version=1))
    xml=xml.replace('</Items>','\n'.join(entries)+'\n</Items>')
    assert len(ET.fromstring(xml).findall('.//Item'))==len(ET.parse(base/ext/'resource.repository').findall('.//Item'))+len(ids)
    (repo/'resource.repository').write_bytes(xml.encode())
    dump(root/'editor_table/resicon.json',idx)
    deps['editor_icon']['items']=sorted(old|set(ids.values()))
    dump(mp/'cloudresdependence.json',deps)
    for opt in ('','res_'):
        f='custom/folder_info/custom_'+opt+'icon_folder_info.py'
        header,s=(base/f).read_text(encoding='utf8').split('data = ')
        data=ast.literal_eval(s)
        for k in ids.values():data['d'][f'ui/{k}' if opt else k]=(2147483647,len(data['d']))
        (root/f).write_text(header+'data = '+repr(data)+'\n',encoding='utf8')

def pack_ui(ids,model_ids, *, mp=mp, sound_ids=()):
    f,=mp.glob('*.gmp'); a=f.read_bytes()
    count=struct.unpack_from('>H',a,46)[0]
    pos=48+6*count;out=bytearray(a[:pos]);done=[]
    for i in range(48,pos,6):
        key,sz=struct.unpack_from('>HI',a,i)
        end=pos+(sz&0x7fffffff)
        if key>=200 and sz>>31:end+=4+struct.unpack_from('>I',a,end)[0]
        data=a[pos:end]
        if key == 116:
            assert not sz>>31
            obj=msgpack.unpackb(zstandard.ZstdDecompressor().decompress(data),strict_map_key=False)
            keys=obj['editor_icon']
            assert keys[-1]==b'\x11' and not set(ids.values()).intersection(keys)
            keys[-1:-1]=ids.values()
            models=obj['editor_model']
            assert models[-1]==b'\x11' and not set(model_ids).intersection(models)
            models[-1:-1]=model_ids
            if sound_ids:
                sounds=obj['editor_sound']
                assert sounds[-1]==b'\x11' and not set(sound_ids).intersection(sounds)
                sounds[-1:-1]=sound_ids
            buf=msgpack.packb(obj,use_bin_type=True)
            assert msgpack.unpackb(buf,strict_map_key=False)==obj
            data=zstandard.ZstdCompressor(level=5).compress(buf)
            struct.pack_into('>I',out,i+2,len(data));done.append(key)
        out.extend(data);pos=end
    assert pos==len(a) and done==[116]
    struct.pack_into('>I',out,18,len(out)-46)
    f.write_bytes(out)


def build():
    assert root.resolve().parent==W.resolve()/'stage'
    assert not root.exists(), 'Select an unused review build number'
    for name,body in files().items():
        assert (W/'src'/name).read_text(encoding='utf8')==body
    shutil.copytree(base,root,ignore=shutil.ignore_patterns('.log','*.log'))
    hdr=load(root/'header.project')
    hdr.update(project_name='AbyssV02',project_id=211563490203674704987853668231905189130)
    dump(root/'header.project',hdr)
    sc=mp/'script'
    (sc/'.log').mkdir(exist_ok=True)
    for f in (W/'src').glob('*.lua'):
        check.no_qa(f.name,f.read_bytes())
        shutil.copyfile(f,sc/f.name)
    subprocess.run(['node',str(W/'pack.cjs'),str(check.LIB),str(root.relative_to(W))],check=True)
    ids=icons()
    register(ids)
    from models32 import register_models
    model_ids=register_models(root)
    deps=load(mp/'cloudresdependence.json')
    deps['editor_model']['items']=sorted(deps['editor_model']['items']+model_ids)
    dump(mp/'cloudresdependence.json',deps)
    config=(sc/'tower_models.lua').read_text(encoding='utf8')
    assert all(str(mid) in config for mid in model_ids)
    pack_ui(ids,model_ids)
    inv=check.inventory(root)
    gmp,=mp.glob('*.gmp')
    h,sections=check.parse(gmp.read_bytes())
    old,before=check.parse((base/gmp.relative_to(root)).read_bytes())
    assert h==old and [k for k in before if before[k]!=sections[k]]==[88,116]
    check.match_scripts(check.script_hashes(sections[88][1]),inv)
    check.check_assets(inv)
    check.check_ground(sections,{k[len(check.ENTRY):]:v for k,v in inv.items() if k.startswith(check.ENTRY)})
    deps=load(mp/'cloudresdependence.json')
    section=msgpack.unpackb(zstandard.ZstdDecompressor().decompress(sections[116][1]),strict_map_key=False)
    assert all(sorted(v[:-1])==deps[k]['items'] for k,v in section.items())
    for name,i in ids.items():
        blob=source(name).read_bytes()
        assert load(root/f'editor_table/editoricon/{i}.json')['md5']==md5(blob)
        g=guid('aby30_'+name+md5(blob))
        assert (root/'custom/CustomImportRepo.local/Texture'/g[:2]/('{'+g+'}')/'texture').read_bytes()==texture(Image.open(source(name)).convert('RGBA'))
    print('PASS L0',root,len(ids),check.sha(gmp.read_bytes()))
    subprocess.run([sys.executable,'-X','utf8','-B',str(W/'verify.py'),str(sc)],check=True)

if __name__=='__main__':
    tag=sys.argv[1]
    assert tag.isdigit()
    root=W/'stage'/('AbyssV02_'+tag)
    mp=root/'maps/EntryMap'
    build()
