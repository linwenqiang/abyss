"""Package the approved PNGs as Y3 local UI textures and register the live UI masks."""
from pathlib import Path
import json,struct,hashlib,uuid,ast,xml.etree.ElementTree as ET
import zstandard,msgpack
from PIL import Image
w=Path(__file__).resolve().parent
base=w.parent/'demo02/Abyss02'
art=w.parents[1]/'outputs/美术'
root=w/'Abyss0322'
mp=root/'maps/EntryMap'
def load(p):return json.loads(p.read_bytes())
def dump(p,x):p.write_text(json.dumps(x,ensure_ascii=False,indent=4),encoding='utf8')
def guid(key):return str(uuid.uuid5(uuid.NAMESPACE_URL,'abyss.local/0322/'+key))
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

def import_all():
    icons=sorted([p for pack in ('接入-战斗03','接入-控制台04') for p in (art/pack/'png').glob('*.png')],key=lambda f:f.stem)
    ids={p.stem:134280000+i for i,p in enumerate(icons)}
    assert len(ids)==len(icons)==37
    src=w/'src/ui_images.lua'
    src.write_text('-- 本版 37 张已确认的分层贴图。编号与工程内 editoricon 一致。\nreturn {\n'+''.join('    %s = %d,\n'%kv for kv in ids.items())+'}\n',encoding='utf8')
    ext='custom/CustomImportRepo.local'
    repo=root/ext
    xml=(base/ext/'resource.repository').read_text(encoding='utf8')
    idx=load(base/'editor_table/resicon.json')
    deps=load(base/'maps/EntryMap/cloudresdependence.json')
    old=set(deps['editor_icon']['items'])
    assert not old.intersection(ids.values())
    entries=[]
    for p in icons:
        k=ids[p.stem]; im=Image.open(p).convert("RGBA")
        assert im.mode=='RGBA'
        blob=p.read_bytes()
        path=f'ui/{k}';name='aby322_'+p.stem;fn=name+'.png'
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
    assert len(ET.fromstring(xml).findall('.//Item'))==len(ET.parse(base/ext/'resource.repository').findall('.//Item'))+37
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
    for name in ('CommandHUD','GameHUD'):
        data=load(base/f'maps/EntryMap/ui/{name}.json')
        update_ui(data,False)
        dump(mp/f'ui/{name}.json',data)
    return ids

def update_ui(data,packed):
    def tup(*values):return list(values)+[b'\x11'] if packed else dict(__tuple__=True,items=list(values))
    if data.get('name')=='CommandHUD':
        for name,x,y in [('portrait_clip',140.,124.),('hp_clip',356.,20.)]:
            data['children'].append(dict(event_list=[],children=[],type=7,uid=guid(name),name=name,visible=False,prefab_sub_key=None,scene_ui_name=None,adapter_option=[False]*4+[0.]*4,pos_data=tup(x/2,y/2,0.,0.,1,1),size=tup(x,y),open_adapter=False,swallow_touches=False,clip_enabled=True,clipping_type=0))
    if data.get('name') in ('mini_map','mini_map_o','mini_map_1'):
        data['open_adapter']=False
        if data['name']=='mini_map':
            data.pop('cap_insets',None);data.pop('is_scale9_enable',None)
    for node in data.get('children',[]):update_ui(node,packed)

def pack_ui(ids):
    f,=mp.glob('*.gmp'); a=f.read_bytes()
    count=struct.unpack_from('>H',a,46)[0]
    pos=48+6*count;out=bytearray(a[:pos]);done=[]
    for i in range(48,pos,6):
        key,sz=struct.unpack_from('>HI',a,i)
        end=pos+(sz&0x7fffffff)
        if key>=200 and sz>>31:end+=4+struct.unpack_from('>I',a,end)[0]
        data=a[pos:end]
        if key in (10,116):
            assert not sz>>31
            obj=msgpack.unpackb(zstandard.ZstdDecompressor().decompress(data),strict_map_key=False)
            if key==10:
                for entry in obj['ui_data']:
                    if entry['name'] in ('CommandHUD','GameHUD'):update_ui(entry,True)
            else:
                keys=obj['editor_icon']
                assert keys[-1]==b'\x11' and not set(ids.values()).intersection(keys)
                keys[-1:-1]=ids.values()
            buf=msgpack.packb(obj,use_bin_type=True)
            assert msgpack.unpackb(buf,strict_map_key=False)==obj
            data=zstandard.ZstdCompressor(level=5).compress(buf)
            struct.pack_into('>I',out,i+2,len(data));done.append(key)
        out.extend(data);pos=end
    assert pos==len(a) and sorted(done)==[10,116]
    struct.pack_into('>I',out,18,len(out)-46)
    f.write_bytes(out)

